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

    static let standard = CuratrPage(
        background: CuratrColor.background,
        text: CuratrColor.text,
        secondaryText: CuratrColor.secondaryText,
        faint: CuratrColor.faint,
        statusBar: .ground
    )

    /// A ground of `background` with `ink` on it; its supporting text and marks are the ink, fainter.
    init(background: Color, ink: Color, statusBar: StatusBarColor) {
        self.init(
            background: background,
            text: ink,
            secondaryText: ink.opacity(0.7),
            faint: ink.opacity(0.25),
            statusBar: statusBar
        )
    }

    private init(background: Color, text: Color, secondaryText: Color, faint: Color, statusBar: StatusBarColor) {
        self.background = background
        self.text = text
        self.secondaryText = secondaryText
        self.faint = faint
        self.statusBar = statusBar
    }
}

extension EnvironmentValues {
    @Entry var curatrPage: CuratrPage = .standard
}

extension View {
    /// Draws this screen's ground, and the text straight on it, in `page`'s colours.
    func curatrPage(_ page: CuratrPage) -> some View {
        environment(\.curatrPage, page)
    }
}
