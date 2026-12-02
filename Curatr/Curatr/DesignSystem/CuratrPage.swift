import SwiftUI

/// The colours a screen's own ground draws with: what's behind everything, and the text and quiet
/// marks set straight on it. Curatr's own (`standard`) unless a screen says otherwise: a List's
/// screen and its Entries' take the List's card and font colours (`ListColorPair.page`).
///
/// Only what sits straight on the ground follows it. Whatever Curatr draws in a shape of its own —
/// a button, pill, field, card or panel, a Rating or a Place — stands on its own surface, so it goes
/// back to Curatr's colours (`curatrShape`), as does a sheet or an overlay presented from the screen.
struct CuratrPage: Equatable {
    let background: Color
    let text: Color
    let secondaryText: Color
    let faint: Color
    /// The status bar's colour over this ground.
    let statusBar: StatusBarColor
    /// Whether text on it is drawn with a thin black outline, which sets it off the ground in
    /// Curatr's bold-bordered way: on a List's own colours, in ink the outline can be seen against
    /// (`outlinedInkContrast`); never on Curatr's.
    var outlinesText: Bool
    /// PROTOTYPE: the List's complementary colours.
    var tint = ListColor(hex: "#FFE7A3")!
    var accent = ListColor(hex: "#74B9FF")!

    static let standard = CuratrPage(
        background: CuratrColor.background,
        text: CuratrColor.text,
        secondaryText: CuratrColor.secondaryText,
        faint: CuratrColor.faint,
        statusBar: .ground,
        outlinesText: false
    )

    /// A List's ground of `background` with `ink` on it, its text outlined unless the ink is too
    /// dark for a black outline to show. Outlined, its supporting text is as solid as the rest,
    /// since an outline shows through translucent text and muddies it.
    init(background: Color, ink: ListColor, statusBar: StatusBarColor) {
        let outlines = StatusBarColor.contrast(ink.luminance, 0) >= Self.outlinedInkContrast
        self.init(
            background: background,
            text: ink.color,
            secondaryText: outlines ? ink.color : ink.color.opacity(0.7),
            faint: ink.color.opacity(0.25),
            statusBar: statusBar,
            outlinesText: outlines
        )
    }

    /// How far ink must stand from the outline's black (WCAG's contrast ratio, the minimum for an
    /// edge to be told apart) to be outlined: relative luminance 0.10 and up. Every coloured preset
    /// clears it, purple the least at 4.7:1; black and the darkest inks, where the outline would
    /// only fatten the letters, don't.
    static let outlinedInkContrast = 3.0

    /// How far the outline reaches past each letter: two pixels on a 3x screen, a little under a
    /// point, enough to show without crowding the letters' own shapes.
    static let textOutlineWidth: CGFloat = 2.0 / 3

    /// The outline on a List's card, whose text is far smaller than a screen's (down to 9pt on a
    /// photo card): one pixel, so it sets the letters off without filling them in.
    static let cardTextOutlineWidth: CGFloat = 1.0 / 3

    private init(background: Color, text: Color, secondaryText: Color, faint: Color, statusBar: StatusBarColor, outlinesText: Bool) {
        self.background = background
        self.text = text
        self.secondaryText = secondaryText
        self.faint = faint
        self.statusBar = statusBar
        self.outlinesText = outlinesText
    }
}

extension EnvironmentValues {
    @Entry var curatrPage: CuratrPage = .standard
}

extension View {
    /// A thin black outline round this text, `width` each way, while `isOn`: four hard shadows,
    /// each laid over the last, so the diagonals fill in too.
    func curatrTextOutline(width: CGFloat = CuratrPage.textOutlineWidth, isOn: Bool = true) -> some View {
        let color: Color = isOn ? .black : .clear
        return shadow(color: color, radius: 0, x: width, y: 0)
            .shadow(color: color, radius: 0, x: -width, y: 0)
            .shadow(color: color, radius: 0, x: 0, y: width)
            .shadow(color: color, radius: 0, x: 0, y: -width)
    }

    /// Draws this screen's ground, and the text straight on it, in `page`'s colours.
    func curatrPage(_ page: CuratrPage) -> some View {
        environment(\.curatrPage, page)
    }
}
