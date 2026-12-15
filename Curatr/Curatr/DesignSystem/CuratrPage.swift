import SwiftUI

/// The colours a screen's own ground draws with: what's behind everything, and the text set
/// straight on it. Curatr's own (`standard`) unless a screen says otherwise: a List's
/// screen and its Entries' take the List's (`ListPalette.page`).
///
/// Only what sits straight on the ground follows it. Whatever Curatr draws in a shape of its own —
/// a button, pill, field, card or panel, a Rating or a Place — stands on its own surface, so it goes
/// back to Curatr's colours (`curatrShape`), as does a sheet or an overlay presented from the screen.
/// A view that fills its own label areas or chips with `tint` or `accent` reads them outside that shape.
struct CuratrPage: Equatable {
    let background: Color
    let text: Color
    let secondaryText: Color
    /// Label areas, and the text on them.
    let tint: Color
    let onTint: Color
    /// Values shown as chips, and the text on them. Never a control's colour (ADR-0013).
    let accent: Color
    let onAccent: Color
    /// The status bar's colour over this ground.
    let statusBar: StatusBarColor
    /// The appearance what's drawn over this ground in Curatr's own colours is in — its separators,
    /// and the menus and dialogs presented from it: dark only on dark mode's own black page. A List
    /// with a card colour of its own takes light's, as dark chrome clashes with its colours. nil
    /// follows the screen's.
    var chrome: ColorScheme? = nil

    static let standard = CuratrPage(
        background: CuratrColor.background,
        text: CuratrColor.text,
        secondaryText: CuratrColor.secondaryText,
        tint: CuratrColor.tintedSurface,
        onTint: CuratrColor.text,
        accent: CuratrColor.selected,
        onAccent: CuratrColor.text,
        statusBar: .ground
    )
}

extension CuratrPage {
    /// The ground of a List's screen, in its colours.
    init(list palette: ListPalette) {
        self.init(
            background: palette.card.color,
            text: palette.ink.color,
            secondaryText: palette.ink.color.opacity(palette.supportingInkOpacity),
            tint: palette.tint.color,
            onTint: palette.tint.ink.color,
            accent: palette.accent.color,
            onAccent: palette.accent.ink.color,
            statusBar: .over(luminance: palette.card.luminance),
            chrome: .light
        )
    }
}

extension CuratrPage {
    /// Curatr's own page in `appearance`, for a List left on the default card, with its label areas
    /// and chips in the List's colours: light's own unless it has a second colour. Its colours are
    /// fixed to `appearance`, so the ground stays dark in dark mode under the List's content, which
    /// draws light (`curatrLightContent()`).
    init(standardWith palette: ListPalette, in appearance: ColorScheme) {
        let theme = CuratrTheme.neobrutalism(for: appearance)
        self.init(
            background: theme.background,
            text: theme.text,
            secondaryText: theme.secondaryText,
            tint: palette.tint.color,
            onTint: palette.tint.ink.color,
            accent: palette.accent.color,
            onAccent: palette.accent.ink.color,
            statusBar: .ground,
            chrome: appearance
        )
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
