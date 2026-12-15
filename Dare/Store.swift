import Foundation
import Observation
import StoreKit

/// The one in-app purchase: unlock every premium deck.
/// The product id comes from Content/manifest.json and has to exist in App Store Connect
/// (or in a StoreKit configuration file) before the price shows up on the paywall.
@Observable
final class Store {
    private(set) var purchased: Bool
    private(set) var product: Product?
    private(set) var isWorking = false
    /// Test builds only: lets you open premium decks without buying.
    private(set) var debugUnlocked: Bool

    @ObservationIgnored private let productID: String
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    private enum Keys {
        static let purchased = "dare.purchased"
        static let debug = "dare.debugUnlocked"
    }

    var isUnlocked: Bool { purchased || debugUnlocked }

    init(productID: String) {
        self.productID = productID
        self.purchased = UserDefaults.standard.bool(forKey: Keys.purchased)
        #if DEBUG
        self.debugUnlocked = UserDefaults.standard.bool(forKey: Keys.debug)
        #else
        self.debugUnlocked = false
        #endif

        guard !productID.isEmpty else { return }
        updatesTask = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        Task { [weak self] in
            await self?.refresh()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    func setDebugUnlocked(_ value: Bool) {
        debugUnlocked = value
        UserDefaults.standard.set(value, forKey: Keys.debug)
    }

    /// Loads the product and checks whether this Apple account already owns it.
    @MainActor
    func refresh() async {
        if product == nil {
            product = try? await Product.products(for: [productID]).first
        }
        var owned = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        setPurchased(owned)
    }

    @MainActor
    func purchase() async {
        guard let product = product, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let result = try await product.purchase()
            if case .success(let verification) = result, case .verified(let transaction) = verification {
                setPurchased(true)
                await transaction.finish()
            }
        } catch {
            // The purchase sheet already told the player what went wrong.
        }
    }

    @MainActor
    func restore() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        try? await AppStore.sync()
        await refresh()
    }

    @MainActor
    private func setPurchased(_ value: Bool) {
        purchased = value
        UserDefaults.standard.set(value, forKey: Keys.purchased)
    }
}
