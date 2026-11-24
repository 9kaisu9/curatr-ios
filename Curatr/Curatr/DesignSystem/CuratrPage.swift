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
    /// Curatr's bold-bordered way: on a List's own colours, whatever the ink; never on Curatr's.
    let outlinesText: Bool

    static let standard = CuratrPage(
        background: CuratrColor.background,
        text: CuratrColor.text,
        secondaryText: CuratrColor.secondaryText,
        faint: CuratrColor.faint,
        statusBar: .ground,
        outlinesText: false
    )

    /// A List's ground of `background` with `ink` on it, its text outlined. Its supporting text is
    /// as solid as the rest, since an outline shows through translucent text and muddies it; only
    /// its faint marks (a divider) are the ink, fainter.
    init(background: Color, ink: ListColor, statusBar: StatusBarColor) {
        self.init(
            background: background,
            text: ink.color,
            secondaryText: ink.color,
            faint: ink.color.opacity(0.25),
            statusBar: statusBar,
            outlinesText: true
        )
    }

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
