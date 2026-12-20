import SwiftUI

/// Game options, comfort filters and app settings.
struct OptionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var askAge = false
    @State private var showWelcome = false
    @State private var showNews = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Group {
                Section {
                    Picker(L("options.heat"), selection: Binding(
                        get: { model.prefs.heat },
                        set: { value in
                            if model.setHeat(value) == .needsAgeCheck {
                                askAge = true
                            }
                        }
                    )) {
                        ForEach(HeatPicker.order) { heat in
                            Text(L("heat." + heat.rawValue)).tag(heat)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(L("heat." + model.prefs.heat.rawValue + ".detail"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text(L("options.heat"))
                }

                Section {
                    Picker(L("options.limit"), selection: $model.prefs.strikeLimit) {
                        ForEach([5, 10, 15], id: \.self) { limit in
                            Text(String(limit)).tag(limit)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(L("options.limit"))
                }

                Section {
                    Toggle(isOn: $model.prefs.groupCards) {
                        label(L("options.group"), detail: L("options.group.detail"))
                    }
                } header: {
                    Text(L("options.game"))
                }

                Section {
                    ForEach(CardTag.all, id: \.self) { tag in
                        Toggle(isOn: blockedBinding(tag)) {
                            label(L("filter." + tag), detail: L("filter." + tag + ".detail"))
                        }
                    }
                } header: {
                    Text(L("options.comfort"))
                } footer: {
                    Text(L("options.comfort.detail"))
                }

                Section {
                    Button(L("options.memory.reset")) {
                        model.forgetPlayedCards()
                    }
                    .disabled(model.rememberedCount == 0)
                } header: {
                    Text(L("options.memory"))
                } footer: {
                    Text(L("options.memory.detail", ["n": String(model.rememberedCount)]))
                }

                Section {
                    Button(L("options.record.reset")) {
                        model.resetHeadToHead()
                    }
                    .disabled(model.prefs.rivalry.isEmpty)
                } header: {
                    Text(L("options.record"))
                } footer: {
                    Text(L("options.record.detail"))
                }

                Section {
                    Toggle(L("options.sound"), isOn: $model.prefs.sound)
                    Toggle(L("options.haptics"), isOn: $model.prefs.haptics)
                    // Only worth showing while some deck is paid.
                    if model.content.manifest.decks.contains(where: { $0.premium }) {
                        Button(L("options.restore")) {
                            Task {
                                await model.store.restore()
                            }
                        }
                        .disabled(model.store.isWorking)
                    }
                    #if DEBUG
                    Toggle(L("options.unlockDebug"), isOn: debugBinding)
                    #endif
                } header: {
                    Text(L("options.app"))
                }

                Section {
                    Button(L("options.about.how")) {
                        showWelcome = true
                    }
                    .accessibilityIdentifier("options-welcome")
                    Button(L("options.about.news")) {
                        showNews = true
                    }
                    .accessibilityIdentifier("options-news")
                    Button(L("options.about.rate")) {
                        openURL(AppLinks.review)
                    }
                    ShareLink(item: AppLinks.store, message: Text(L("options.about.share.text"))) {
                        Text(L("options.about.share"))
                    }
                    Button(L("options.about.support")) {
                        openURL(AppLinks.support)
                    }
                    .accessibilityIdentifier("options-support")
                    Button(L("options.about.privacy")) {
                        openURL(AppLinks.privacy)
                    }
                    .accessibilityIdentifier("options-privacy")
                } header: {
                    Text(L("options.about"))
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("options.about.promise"))
                        Text(versionLine)
                            .accessibilityIdentifier("options-version")
                    }
                }
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.backgroundDeep)
            .tint(Theme.success)
            .navigationTitle(L("options.title"))
            .toolbarBackground(Theme.backgroundDeep, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("options.done")) {
                        dismiss()
                    }
                }
            }
        }
        // On an iPad: a page-sized sheet with bigger type.
        .padSystemSheet()
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showNews) {
            WhatsNewView(onDone: {
                showNews = false
            })
        }
        .fullScreenCover(isPresented: $showWelcome) {
            WelcomeView {
                showWelcome = false
            }
        }
        .alert(L("age.title"), isPresented: $askAge) {
            Button(L("age.confirm")) {
                model.confirmAdult()
                _ = model.setHeat(.wild)
            }
            Button(L("age.cancel"), role: .cancel) {}
        } message: {
            Text(L("age.body.heat"))
        }
    }

    /// The version and build of the app, so a bug report can say which one it was.
    private var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return L("options.version", ["v": version, "b": build])
    }

    private func label(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func blockedBinding(_ tag: String) -> Binding<Bool> {
        Binding(
            get: { model.isBlocked(tag) },
            set: { model.setBlocked(tag, $0) }
        )
    }

    private var debugBinding: Binding<Bool> {
        Binding(
            get: { model.store.debugUnlocked },
            set: { model.store.setDebugUnlocked($0) }
        )
    }
}

/// Where the app lives on the App Store.
enum AppLinks {
    static let appID = "6742521615"
    static let store = URL(string: "https://apps.apple.com/app/id" + appID)!
    static let review = URL(string: "https://apps.apple.com/app/id" + appID + "?action=write-review")!
    /// The app's own page, the one its App Store listing points at.
    static let support = URL(string: "https://robertamarin.github.io/DareDeck/#support")!
    static let privacy = URL(string: "https://robertamarin.github.io/DareDeck/#privacy")!
}

/// Shown when a locked deck is tapped.
struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let store = model.store
        SheetScaffold(title: L("paywall.title")) {
            HStack(spacing: -4) {
                ForEach(model.content.manifest.decks.filter { $0.premium }) { deck in
                    DeckIcon(deck: deck, size: 60)
                }
            }
            .padding(.leading, -6)
            ForEach(["paywall.line1", "paywall.line2", "paywall.line3"], id: \.self) { key in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Glyph("check", size: 17)
                        .foregroundStyle(Theme.success)
                    Text(L(key))
                        .font(Theme.rounded(16, .bold))
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
            }

            if let product = store.product {
                Button(L("paywall.buy", ["price": product.displayPrice])) {
                    Task {
                        await store.purchase()
                    }
                }
                .buttonStyle(BigButtonStyle.deck(model.content.manifest.decks.first))
                .disabled(store.isWorking)
                .padding(.top, 10)
            } else {
                Text(L("paywall.unavailable"))
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 10)
            }

            Button(L("paywall.restore")) {
                Task {
                    await store.restore()
                }
            }
            .buttonStyle(BigButtonStyle.plain)
            .disabled(store.isWorking)

            Button(L("paywall.close")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.plain)
        }
        .task {
            await store.refresh()
        }
        .onChange(of: store.isUnlocked) { _, unlocked in
            if unlocked {
                dismiss()
            }
        }
    }
}

/// The one heat setting for the whole app: dares, party games and everything in between.
struct HeatPicker: View {
    let heat: Heat
    let onPick: (Heat) -> Void

    /// Mildest to wildest. The Options screen lists them in the same order.
    static let order: [Heat] = [.chill, .classic, .rising, .wild]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(Self.order) { option in
                    chip(option)
                }
            }
            Text(L("heat." + heat.rawValue + ".detail"))
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
                .animation(nil, value: heat)
        }
    }

    private func chip(_ option: Heat) -> some View {
        let on = option == heat
        return Button {
            onPick(option)
        } label: {
            VStack(spacing: 4) {
                StickerIcon(name: "IconSmall-heat-" + option.rawValue, size: 30)
                    .scaleEffect(on ? 1.12 : 1)
                    .rotationEffect(.degrees(on ? -6 : 0))
                Text(L("heat." + option.rawValue))
                    .font(Theme.rounded(13, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? .white : .white.opacity(0.75))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .sticker(on ? Self.color(option) : Theme.surface2, radius: 16, depth: on ? 4 : 3, line: 2.5)
            .padding(.bottom, 4)
            .scaleEffect(on ? 1.04 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("heat." + option.rawValue))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("heat-" + option.rawValue)
    }

    static func symbol(_ heat: Heat) -> String {
        switch heat {
        case .chill: return "snowflake"
        case .classic: return "dice"
        case .rising: return "thermometer"
        case .wild: return "flame"
        }
    }

    static func color(_ heat: Heat) -> Color {
        switch heat {
        case .chill: return Color(hex: "#0EA5E9")
        case .classic: return Color(hex: "#8B5CF6")
        case .rising: return Color(hex: "#F97316")
        case .wild: return Theme.danger
        }
    }
}

/// Asked once, the first time an adult deck or Wild heat is picked.
struct AgeGateView: View {
    /// What needs the check: a deck (the default) or Wild heat ("age.body.heat").
    var message: String = L("age.body")
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        SheetScaffold(title: L("age.title")) {
            Text(message)
                .font(Theme.rounded(16, .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 10)
            Button(L("age.confirm"), action: onConfirm)
                .buttonStyle(BigButtonStyle.white)
            Button(L("age.cancel"), action: onCancel)
                .buttonStyle(BigButtonStyle.plain)
        }
    }
}
