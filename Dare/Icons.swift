import SwiftUI

// Every icon in the app is our own art. Full-color stickers are drawn with StickerIcon.
// Small one-color icons for buttons are the Glyph-* images in the asset catalog: they are
// template images, so they take the color of the text around them.

/// A small one-color icon, like the X on a close button. `name` is the part after "Glyph-".
struct Glyph: View {
    let name: String
    var size: CGFloat

    init(_ name: String, size: CGFloat = 18) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image("Glyph-" + name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension Label where Title == Text, Icon == Glyph {
    /// A label with one of our glyphs instead of a system symbol.
    init(_ title: String, glyph: String, size: CGFloat = 18) {
        self.init {
            Text(title)
        } icon: {
            Glyph(glyph, size: size)
        }
    }
}
