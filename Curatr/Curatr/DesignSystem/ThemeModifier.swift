import SwiftUI

/// Draws the app in the theme in use, following a change at once on every screen, with nothing
/// restarted and navigation kept: colours, type and drawing all read it from here
/// (`curatrThemeChoice`). What the system draws (date pickers, the keyboard) follows the theme's
/// light or dark, so the two always agree.
struct ThemeModifier: ViewModifier {
    /// The signed-in Account, whose Curatr Pro decides whether a paid theme draws; `nil` signed out.
    let account: AccountID?
    /// Whether auth has said who's signed in yet. Until it has, the app draws for whoever was signed
    /// in last, so a subscriber's theme shows from the first frame.
    let hasRestored: Bool
    var store = ThemeStore.shared

    func body(content: Content) -> some View {
        let drawn = hasRestored ? store.drawn(for: account) : store.drawnAtLaunch()
        content
            .onChange(of: account, initial: true) { _, account in
                if hasRestored { store.noteSignedIn(account) }
            }
            .onChange(of: hasRestored) { _, hasRestored in
                if hasRestored { store.noteSignedIn(account) }
            }
            .environment(\.curatrThemeChoice, drawn.id)
            .preferredColorScheme(drawn.colorScheme)
            .environment(store)
    }
}
