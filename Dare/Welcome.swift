import SwiftUI

// The first thing a new player sees: three short pages on what the app is, then straight to Home.
// It opens once, and again from Options whenever someone asks for it.

struct WelcomeView: View {
    let onDone: () -> Void
    @State private var page = 0

    struct Page: Identifiable {
        let id: Int
        let icon: String
        let color: Color
        let title: String
        let detail: String
    }

    static var pages: [Page] {
        [
            Page(
                id: 0,
                icon: "Icon-confetti",
                color: Color(hex: "#FF2D6F"),
                title: L("welcome.games.title"),
                detail: L("welcome.games.detail", ["n": String(HomeGame.allCases.count)])
            ),
            Page(
                id: 1,
                icon: "Icon-phone",
                color: Color(hex: "#2F9BFF"),
                title: L("welcome.phones.title"),
                detail: L("welcome.phones.detail")
            ),
            Page(
                id: 2,
                icon: "Icon-skull",
                color: Color(hex: "#F97316"),
                title: L("welcome.stakes.title"),
                detail: L("welcome.stakes.detail")
            )
        ]
    }

    var body: some View {
        let pages = WelcomeView.pages
        let last = page >= pages.count - 1
        return ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        onDone()
                    } label: {
                        Text(L("welcome.skip"))
                            .font(Theme.rounded(15, .heavy))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 8)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(last ? 0 : 1)
                    .disabled(last)
                    .accessibilityIdentifier("welcome-skip")
                }
                .padding(.horizontal, 16)
                Image("DareDaddy")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 58)
                    .shadow(color: Theme.ink, radius: 0, x: 0, y: 2)
                    .padding(.horizontal, 60)
                    .accessibilityLabel("Dare Daddy")
                    .accessibilityAddTraits(.isHeader)
                TabView(selection: $page) {
                    ForEach(pages) { item in
                        card(item)
                            .tag(item.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: 7) {
                    ForEach(pages) { item in
                        Capsule()
                            .fill(item.id == page ? Color.white : Color.white.opacity(0.3))
                            .frame(width: item.id == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: page)
                .accessibilityHidden(true)
                Button(last ? L("welcome.start") : L("welcome.next")) {
                    if last {
                        onDone()
                    } else {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            page += 1
                        }
                    }
                }
                .buttonStyle(BigButtonStyle.white)
                .accessibilityIdentifier("welcome-next")
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 16)
            }
            // On an iPad the pages are drawn bigger instead of sitting small in the middle.
            .duoStage()
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    private func card(_ item: Page) -> some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .fill(Theme.ink)
                    .frame(width: 210, height: 210)
                    .offset(y: 7)
                Circle()
                    .fill(item.color)
                    .frame(width: 210, height: 210)
                Circle()
                    .strokeBorder(Theme.ink, lineWidth: 3.5)
                    .frame(width: 210, height: 210)
                StickerIcon(name: item.icon, size: 150)
                    .bob()
            }
            .padding(.bottom, 12)
            Text(item.title)
                .font(Theme.rounded(30, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(item.detail)
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 30)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("welcome-page-\(item.id)")
    }
}

/// The opening moment: the logo lands with a bounce, confetti goes off, and the cover lifts to
/// show Home while the confetti is still falling. A little over a second, once per launch.
struct SplashView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The cover is lifting: time for Home to make its entrance.
    let onReveal: () -> Void
    /// The last of the confetti has fallen.
    let onDone: () -> Void
    @State private var landed = false
    @State private var party = false
    @State private var revealed = false

    private var logoScale: CGFloat {
        if reduceMotion { return 1 }
        if revealed { return 1.3 }
        return landed ? 1 : 0.3
    }

    var body: some View {
        ZStack {
            ScreenBackground()
                .opacity(revealed ? 0 : 1)
            if party && !reduceMotion {
                ConfettiBurst(colors: [Theme.gold, Theme.pink, Theme.success, Theme.danger, .white], count: 80)
                    .ignoresSafeArea()
            }
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 320)
                .padding(.horizontal, 36)
                .shadow(color: Theme.ink, radius: 0, x: 0, y: 4)
                .scaleEffect(logoScale)
                .rotationEffect(.degrees(landed || reduceMotion ? 0 : -14))
                .opacity(landed && !revealed ? 1 : 0)
                .accessibilityHidden(true)
        }
        .allowsHitTesting(!revealed)
        .task {
            await run()
        }
    }

    @MainActor
    private func run() async {
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.5)) {
            landed = true
        }
        try? await Task.sleep(for: .milliseconds(220))
        model.tap()
        party = true
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 450 : 780))
        withAnimation(.easeInOut(duration: 0.35)) {
            revealed = true
        }
        onReveal()
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 400 : 5000))
        onDone()
    }
}
