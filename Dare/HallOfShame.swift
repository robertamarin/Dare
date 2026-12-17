import SwiftUI
import AVFoundation
import AVKit
import UIKit

// The Hall of Shame: every punishment someone filmed, kept on this phone to watch and share.

/// One filmed punishment.
struct ShameClip: Codable, Equatable, Identifiable {
    let id: String
    let loser: String
    let punishment: String
    let game: String
    let date: Date

    var file: String { id + ".mov" }
}

/// The videos and a list of who did what, in Application Support/HallOfShame.
@Observable
final class ShameStore {
    private(set) var clips: [ShameClip] = []
    @ObservationIgnored let folder: URL

    /// `folder` is for the tests.
    init(folder: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let base = folder ?? support.appendingPathComponent("HallOfShame", isDirectory: true)
        self.folder = base
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let index = base.appendingPathComponent("index.json")
        if let data = try? Data(contentsOf: index), let list = try? JSONDecoder().decode([ShameClip].self, from: data) {
            clips = list.filter { FileManager.default.fileExists(atPath: base.appendingPathComponent($0.file).path) }
        }
    }

    private var indexURL: URL {
        folder.appendingPathComponent("index.json")
    }

    func url(for clip: ShameClip) -> URL {
        folder.appendingPathComponent(clip.file)
    }

    /// Moves a video in, newest first, so a two minute clip does not sit on the phone twice.
    /// Copies it when it cannot be moved. Returns nil if the file could not be kept at all.
    @discardableResult
    func add(video: URL, loser: String, punishment: String, game: String) -> ShameClip? {
        let clip = ShameClip(id: UUID().uuidString, loser: loser, punishment: punishment, game: game, date: Date())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try FileManager.default.moveItem(at: video, to: url(for: clip))
        } catch {
            do {
                try FileManager.default.copyItem(at: video, to: url(for: clip))
            } catch {
                return nil
            }
        }
        clips.insert(clip, at: 0)
        save()
        return clip
    }

    func delete(_ clip: ShameClip) {
        try? FileManager.default.removeItem(at: url(for: clip))
        clips.removeAll { $0.id == clip.id }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(clips) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}

struct HallOfShameView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var playing: ShameClip?
    @State private var deleting: ShameClip?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("shame.title"))
                            .font(Theme.rounded(34, .black))
                            .hardShadow(3)
                        Text(L("shame.detail"))
                            .font(Theme.rounded(15, .semibold))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button {
                        dismiss()
                    } label: {
                        Glyph("close", size: 18)
                            .frame(width: 40, height: 40)
                            .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.surface2), depth: 3, line: 2.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("over.poster.close"))
                    .accessibilityIdentifier("shame-close")
                }
                if model.shame.clips.isEmpty {
                    VStack(spacing: 12) {
                        StickerIcon(name: "Icon-camera", size: 110)
                        Text(L("shame.empty"))
                            .font(Theme.rounded(17, .heavy))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .sticker(Theme.surface2, radius: 22, depth: 4)
                    .accessibilityIdentifier("shame-empty")
                }
                ForEach(model.shame.clips) { clip in
                    row(clip)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .padSheet()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
        .sheet(item: $playing) { clip in
            ShamePlayer(clip: clip, url: model.shame.url(for: clip))
        }
        .confirmationDialog(
            L("shame.delete.title"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("shame.delete"), role: .destructive) {
                if let clip = deleting {
                    model.shame.delete(clip)
                }
                deleting = nil
            }
            Button(L("shame.keep"), role: .cancel) {
                deleting = nil
            }
        }
    }

    private func row(_ clip: ShameClip) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                model.tap()
                playing = clip
            } label: {
                ShameThumb(url: model.shame.url(for: clip))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("shame.play"))
            VStack(alignment: .leading, spacing: 4) {
                Text(clip.loser)
                    .font(Theme.rounded(19, .black))
                Text(clip.punishment)
                    .font(Theme.rounded(14, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(clip.game + "  " + clip.date.formatted(date: .abbreviated, time: .shortened))
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    ShareLink(item: model.shame.url(for: clip)) {
                        Label(L("shame.share"), glyph: "share")
                            .font(Theme.rounded(13, .black))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .stickerCapsule(Theme.gold, depth: 2, line: 2)
                    }
                    Button {
                        deleting = clip
                    } label: {
                        Glyph("trash", size: 16)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 30)
                            .stickerCapsule(Theme.danger, depth: 2, line: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("shame.delete"))
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
    }
}

/// The first frame of a video, with a play button on it.
struct ShameThumb: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Theme.ink)
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            Glyph("play", size: 27)
                .foregroundStyle(.white)
                .shadow(radius: 4)
        }
        .frame(width: 84, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2.5))
        .task(id: url) {
            image = await ShameThumb.firstFrame(url)
        }
    }

    static func firstFrame(_ url: URL) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 300, height: 400)
        guard let result = try? await generator.image(at: .zero) else { return nil }
        return UIImage(cgImage: result.image)
    }
}

/// Plays one video, with the punishment underneath and a share button.
struct ShamePlayer: View {
    let clip: ShameClip
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VideoPlayer(player: player)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxHeight: .infinity)
            Text(clip.loser)
                .font(Theme.rounded(22, .black))
            Text(clip.punishment)
                .font(Theme.rounded(15, .semibold))
                .fixedSize(horizontal: false, vertical: true)
            ShareLink(item: url) {
                Label(L("shame.share"), glyph: "share")
            }
            .buttonStyle(BigButtonStyle.color(Theme.danger))
        }
        .foregroundStyle(.white)
        .padding(20)
        .presentationBackground(Theme.backgroundDeep)
        .preferredColorScheme(.dark)
        .onAppear {
            // Videos play out loud even with the ringer off.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])
            let made = AVPlayer(url: url)
            player = made
            made.play()
        }
        .onDisappear {
            player?.pause()
            // Back to the sound effects' setting: loud on silent, and mixed with the party's music.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
    }
}
