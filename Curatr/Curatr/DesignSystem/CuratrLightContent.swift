import SwiftUI

// Dark mode is for Curatr's own surroundings: Home, Profile, sheets, dialogs and menus. What sits on
// a List — its Entry rows, its map and search bar, an Entry's header and spec sheet — keeps light
// mode's colours, as dark controls clash with a List's own colours (#289). Every `CuratrColor` role
// resolves light or dark where it's drawn, so that content is drawn under a light `colorScheme`;
// what needs the surroundings' appearance there (a List's palette, a sheet presented from it) reads
// `curatrAppearance`.

extension EnvironmentValues {
    /// The appearance outside the nearest `curatrLightContent()`; nil outside any.
    @Entry var surroundingAppearance: ColorScheme?

    /// The appearance Curatr's own surroundings draw in: the app's, even inside content that's drawn
    /// light. What a List's own colours are worked out for (`ListDetails.palette(in:)`).
    var curatrAppearance: ColorScheme { surroundingAppearance ?? colorScheme }
}

extension View {
    /// Draws this, what sits on a List or an Entry, in light mode's colours whatever the appearance.
    func curatrLightContent() -> some View {
        modifier(CuratrLightContent())
    }

    /// Back to the surroundings' appearance, for what's presented over content that's drawn light (a
    /// sheet, a dialog, a menu): those are Curatr's own, so they go dark in dark mode.
    func curatrSurroundings() -> some View {
        modifier(CuratrSurroundings())
    }
}

private struct CuratrLightContent: ViewModifier {
    @Environment(\.curatrAppearance) private var appearance

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .environment(\.surroundingAppearance, appearance)
    }
}

private struct CuratrSurroundings: ViewModifier {
    @Environment(\.curatrAppearance) private var appearance

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, appearance)
            .environment(\.surroundingAppearance, nil)
    }
}
