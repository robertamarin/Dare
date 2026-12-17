import SwiftUI
import UIKit

// The iPad. A phone screen stretched across an iPad is tiny type floating in empty space, so on
// a big screen each screen is laid out at a phone-like width and then blown up to fill the
// display: text, buttons, padding and stickers all grow together and keep the phone's proportions.
// Screens with room for more (the home screen, the dare game, the party pages) also read
// `padCanvas` and change their layout, with columns when the iPad is on its side.
// Everything here only switches on for an iPad with a regular width (full screen or a wide
// split), so a phone, and an iPad in Slide Over, keep the phone layout exactly.

/// What a screen knows about the iPad canvas it is drawn on. Nil on a phone.
struct PadCanvasInfo: Equatable {
    /// The size the screen is laid out at, in canvas points, before it is blown up.
    var size: CGSize
    /// How much the canvas is blown up.
    var scale: CGFloat
    /// The iPad is on its side, with room for columns next to each other.
    var wide: Bool
}

private struct PadCanvasKey: EnvironmentKey {
    static let defaultValue: PadCanvasInfo? = nil
}

extension EnvironmentValues {
    /// The iPad canvas this view is drawn on, or nil on a phone and on the TV.
    var padCanvas: PadCanvasInfo? {
        get { self[PadCanvasKey.self] }
        set { self[PadCanvasKey.self] = newValue }
    }
}

/// A whole screen, or a sheet that floats over one.
enum PadCanvasKind {
    case screen, sheet

    /// The smallest size the canvas is laid out at. A bigger window blows it up to fit,
    /// never by more than `PadCanvas.largest`.
    fileprivate var design: CGSize {
        switch self {
        case .screen: return CGSize(width: 680, height: 720)
        case .sheet: return CGSize(width: 480, height: 600)
        }
    }
}

enum PadCanvas {
    /// Never more than half as big again as a phone, so nothing turns cartoonish.
    static let largest: CGFloat = 1.5

    /// True on an iPad, where the canvas and the bigger sheets may switch on.
    static var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    /// How much a canvas of this kind is blown up in a window this size.
    static func scale(for window: CGSize, kind: PadCanvasKind) -> CGFloat {
        guard window.width > 1, window.height > 1 else { return 1 }
        let fit = min(window.width / kind.design.width, window.height / kind.design.height)
        return min(max(fit, 1), largest)
    }
}

/// Lays the content out at a phone-like size and scales it up to fill the space it is given,
/// like the TV screen does. The safe areas are handed to the content in canvas points, so
/// backdrops that ignore them still reach the edges of the display.
private struct PadCanvasModifier: ViewModifier {
    let kind: PadCanvasKind
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// A canvas this one sits in. A screen never scales twice; a sheet inherits it from the
    /// screen that opened it, which says the sheet is on a big iPad.
    @Environment(\.padCanvas) private var outer
    /// The whole space, keyboard and all, so the scale holds still while the keyboard is up.
    @State private var window: CGSize = .zero

    private var active: Bool {
        guard PadCanvas.isPad else { return false }
        switch kind {
        case .screen:
            return sizeClass == .regular && outer == nil
        case .sheet:
            return sizeClass == .regular || outer != nil
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            GeometryReader { box in
                let room = window.width > 1 ? window : box.size
                let scale = PadCanvas.scale(for: room, kind: kind)
                let insets = box.safeAreaInsets
                let size = CGSize(width: box.size.width / scale, height: box.size.height / scale)
                content
                    .safeAreaPadding(EdgeInsets(
                        top: insets.top / scale,
                        leading: insets.leading / scale,
                        bottom: insets.bottom / scale,
                        trailing: insets.trailing / scale
                    ))
                    .environment(\.padCanvas, PadCanvasInfo(
                        size: size,
                        scale: scale,
                        wide: room.width > room.height * 1.15
                    ))
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(scale)
                    .frame(width: box.size.width, height: box.size.height)
            }
            .ignoresSafeArea(.container)
            .background {
                GeometryReader { whole in
                    Color.clear
                        .onAppear {
                            window = whole.size
                        }
                        .onChange(of: whole.size) { _, now in
                            window = now
                        }
                }
                .ignoresSafeArea()
            }
        } else {
            content
        }
    }
}

/// The bigger iPad sheet: a page-sized sheet with the same scaled type as the screen under it.
private struct PadSheetModifier: ViewModifier {
    /// False for sheets that keep their own system look and only get the bigger size.
    var scaled = true
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.padCanvas) private var outer

    private var active: Bool {
        PadCanvas.isPad && (sizeClass == .regular || outer != nil)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            if #available(iOS 18.0, *) {
                inner(content)
                    .presentationSizing(.page)
            } else {
                inner(content)
            }
        } else {
            content
        }
    }

    @ViewBuilder
    private func inner(_ content: Content) -> some View {
        if scaled {
            content.modifier(PadCanvasModifier(kind: .sheet))
        } else {
            // A system list grows with Dynamic Type instead of being scaled.
            content.dynamicTypeSize(.xxxLarge)
        }
    }
}

/// Keeps a block a comfortable width on the iPad canvas, centered. Does nothing on a phone.
private struct PadColumnModifier: ViewModifier {
    let width: CGFloat
    @Environment(\.padCanvas) private var pad

    @ViewBuilder
    func body(content: Content) -> some View {
        if pad != nil {
            content
                .frame(maxWidth: width)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

extension View {
    /// A whole screen on the iPad canvas. Does nothing on a phone or in Slide Over.
    func padCanvas() -> some View {
        modifier(PadCanvasModifier(kind: .screen))
    }

    /// Put on the root of a sheet: on an iPad the sheet is page sized and its content is
    /// scaled like the screen behind it. Does nothing on a phone.
    func padSheet() -> some View {
        modifier(PadSheetModifier())
    }

    /// Put on the root of a sheet drawn with system controls (a Form): page sized on an iPad,
    /// with bigger Dynamic Type instead of scaling. Does nothing on a phone.
    func padSystemSheet() -> some View {
        modifier(PadSheetModifier(scaled: false))
    }

    /// No wider than `width` canvas points on the iPad, centered. Does nothing on a phone.
    func padColumn(_ width: CGFloat) -> some View {
        modifier(PadColumnModifier(width: width))
    }
}
