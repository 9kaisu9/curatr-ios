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
    /// Whether text on it is drawn with a thin black outline: near-white ink, which a black line sets
    /// off the ground in Curatr's bold-bordered way. Coloured or dark ink never is.
    let outlinesText: Bool

    static let standard = CuratrPage(
        background: CuratrColor.background,
        text: CuratrColor.text,
        secondaryText: CuratrColor.secondaryText,
        faint: CuratrColor.faint,
        statusBar: .ground,
        outlinesText: false
    )

    /// A ground of `background` with `ink` on it; its supporting text and marks are the ink, fainter.
    /// Near-white ink (`outlinedInk`) is outlined, and its supporting text is then as solid as the
    /// rest: an outline shows through translucent text and muddies it.
    init(background: Color, ink: ListColor, statusBar: StatusBarColor) {
        let outlines = ink.luminance >= Self.outlinedInk
        self.init(
            background: background,
            text: ink.color,
            secondaryText: outlines ? ink.color : ink.color.opacity(0.7),
            faint: ink.color.opacity(0.25),
            statusBar: statusBar,
            outlinesText: outlines
        )
    }

    /// How light ink must be to be outlined, as relative luminance (0 black, 1 white): white and
    /// the palest tints, while every coloured preset (yellow, the brightest, is about 0.5) isn't.
    static let outlinedInk = 0.75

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
    /// A thin black outline round this text, 1pt each way: four hard shadows, each laid over the
    /// last, so the diagonals fill in too.
    func curatrTextOutline() -> some View {
        shadow(color: .black, radius: 0, x: 1, y: 0)
            .shadow(color: .black, radius: 0, x: -1, y: 0)
            .shadow(color: .black, radius: 0, x: 0, y: 1)
            .shadow(color: .black, radius: 0, x: 0, y: -1)
    }

    /// Draws this screen's ground, and the text straight on it, in `page`'s colours.
    func curatrPage(_ page: CuratrPage) -> some View {
        environment(\.curatrPage, page)
    }
}
