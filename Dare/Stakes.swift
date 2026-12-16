import SwiftUI
import UIKit
import UniformTypeIdentifiers

// The stakes: before a game the group agrees what the loser has to do. At the end the loser
// pays up, and someone films it for the Hall of Shame.

enum Stakes {
    static let maxLength = 120

    /// A random punishment from lines.json, different from the one showing.
    static func suggestion(not previous: String?, loser: String = "") -> String {
        ContentStore.shared.line("stakes", ["name": loser], not: previous) ?? ""
    }
}

/// Where the group sets the stakes before a game.
struct StakesCard: View {
    @Binding var text: String
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 17, weight: .black))
                    .foregroundStyle(Theme.danger)
                Text(L("stakes.title"))
                    .font(Theme.rounded(19, .black))
                Spacer(minLength: 0)
                if !text.isEmpty {
                    Button(L("stakes.clear")) {
                        typing = false
                        text = ""
                    }
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("stakes-clear")
                }
            }
            Text(L("stakes.detail"))
                .font(Theme.rounded(13.5, .semibold))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PartyField(
                text: $text,
                placeholder: L("stakes.placeholder"),
                limit: Stakes.maxLength,
                id: "stakes-field",
                lines: 3,
                typing: $typing
            )
            Button {
                typing = false
                PartyFX.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                    text = Stakes.suggestion(not: text)
                }
            } label: {
                Label(L("stakes.suggest"), systemImage: "dice.fill")
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("stakes-suggest")
        }
        .foregroundStyle(.white)
        .padding(16)
        .sticker(Theme.surface, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }
}

/// The stakes on their own page, opened from the home screen.
struct StakesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("stakes.home"))
                    .font(Theme.rounded(32, .black))
                    .hardShadow(3)
                StakesCard(text: Binding(
                    get: { model.stakes },
                    set: { model.stakes = $0 }
                ))
                Button(L("stakes.done")) {
                    model.tap()
                    dismiss()
                }
                .buttonStyle(BigButtonStyle.danger)
                .accessibilityIdentifier("stakes-done")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }
}

/// A small reminder of the stakes, at the top of a game: a flame that shows the full punishment when tapped.
struct StakesBadge: View {
    let text: String
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Image(systemName: "flame.fill")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.danger), depth: 3, line: 2.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("stakes.badge", ["text": text]))
        .accessibilityIdentifier("stakes-badge")
        .popover(isPresented: $showing, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Label(L("stakes.home"), systemImage: "flame.fill")
                    .font(Theme.rounded(13, .black))
                    .foregroundStyle(Theme.danger)
                Text(text)
                    .font(Theme.rounded(17, .heavy))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 280, alignment: .leading)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Theme.paper)
        }
    }
}

/// The end of a game: who lost, what they have to do, and a camera to film it.
struct PunishmentCard: View {
    let loser: String
    /// What the group agreed before the game. Empty means the loser draws one now.
    let stakes: String
    /// The game, for the Hall of Shame.
    let game: String
    /// False on a TV, which can only show the card.
    var canRecord = true
    @State private var drawn: String?

    var body: some View {
        let punishment: String? = stakes.isEmpty ? drawn : stakes
        VStack(spacing: 10) {
            Text(L("stakes.punishment"))
                .font(Theme.rounded(13, .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .stickerCapsule(Theme.danger, depth: 2, line: 2)
                .rotationEffect(.degrees(-2))
            Text(L("stakes.loser", ["name": loser]))
                .font(Theme.rounded(15, .heavy))
                .foregroundStyle(Theme.ink.opacity(0.7))
                .multilineTextAlignment(.center)
            Text(punishment ?? L("stakes.none"))
                .font(Theme.rounded(punishment == nil ? 16 : 21, .heavy))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .id(punishment ?? "")
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .accessibilityIdentifier("punishment-text")
            if stakes.isEmpty && canRecord {
                Button(punishment == nil ? L("over.forfeit.draw") : L("over.forfeit.again")) {
                    PartyFX.warn()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                        drawn = Stakes.suggestion(not: drawn, loser: loser)
                    }
                }
                .buttonStyle(punishment == nil ? BigButtonStyle.danger : BigButtonStyle.plainCompact)
                .accessibilityIdentifier("punishment-draw")
            }
            if canRecord, let punishment = punishment {
                RecordShameButton(loser: loser, punishment: punishment, game: game)
            }
        }
        .padding(16)
        .sticker(Theme.paper, radius: 24, depth: 6)
        .padding(.bottom, 6)
    }
}

/// Films the loser doing their punishment and keeps the video in the Hall of Shame.
struct RecordShameButton: View {
    @Environment(AppModel.self) private var model
    let loser: String
    let punishment: String
    let game: String
    @State private var recording = false
    @State private var saved = 0
    @State private var showHall = false

    var body: some View {
        VStack(spacing: 8) {
            Button {
                model.tap()
                recording = true
            } label: {
                Label(L(saved > 0 ? "shame.again" : "shame.record"), systemImage: "video.fill")
            }
            .buttonStyle(VideoRecorder.available ? BigButtonStyle.danger : BigButtonStyle.off)
            .disabled(!VideoRecorder.available)
            .accessibilityIdentifier("shame-record")
            if !VideoRecorder.available {
                Text(L("shame.noCamera"))
                    .font(Theme.rounded(12.5, .semibold))
                    .foregroundStyle(Theme.ink.opacity(0.6))
            }
            if saved > 0 {
                Button {
                    showHall = true
                } label: {
                    Label(L("shame.saved"), systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("shame-saved")
            }
        }
        .fullScreenCover(isPresented: $recording) {
            VideoRecorder { url in
                recording = false
                guard let url = url else { return }
                if model.shame.add(video: url, loser: loser, punishment: punishment, game: game) != nil {
                    saved += 1
                    model.cheer()
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showHall) {
            HallOfShameView()
                .environment(model)
        }
    }
}

/// The phone's own camera screen, set to film video. Hands back the video file, or nil if cancelled.
struct VideoRecorder: UIViewControllerRepresentable {
    let onDone: (URL?) -> Void

    static var available: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
            && (UIImagePickerController.availableMediaTypes(for: .camera) ?? []).contains(UTType.movie.identifier)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        // The media types have to be set before switching the camera to video.
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.videoQuality = .typeHigh
        picker.videoMaximumDuration = 120
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onDone: onDone)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onDone: (URL?) -> Void

        init(onDone: @escaping (URL?) -> Void) {
            self.onDone = onDone
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone(info[.mediaURL] as? URL)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onDone(nil)
        }
    }
}
