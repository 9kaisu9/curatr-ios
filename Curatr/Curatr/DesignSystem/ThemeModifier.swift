import SwiftUI

/// Draws the app in the theme in use, following a change at once on every screen, with nothing
/// restarted and navigation kept: colours, type and drawing all read it from here
/// (`curatrThemeChoice`). What the system draws (date pickers, the keyboard) follows the theme's
/// light or dark, so the two always agree.
struct ThemeModifier: ViewModifier {
    /// The signed-in Account, whose Curatr Pro decides whether a paid theme draws; `nil` signed out.
    let account: AccountID?
    var store = ThemeStore.shared

    func body(content: Content) -> some View {
        let drawn = store.drawn(for: account)
        content
            .environment(\.curatrThemeChoice, drawn.id)
            .preferredColorScheme(drawn.colorScheme)
            .environment(store)
    }
}
