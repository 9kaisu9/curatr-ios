import SwiftUI
import UIKit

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
            .onChange(of: drawn.id, initial: true) { _, id in Self.applyToWindows(id) }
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

    /// A sheet, a full-screen cover and a dialog's overlay are each presented apart from the screen
    /// under them, and read the theme back from their own UIKit traits rather than from SwiftUI's
    /// environment. Setting it on every window too is what reaches them.
    @MainActor
    private static func applyToWindows(_ id: String) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.traitOverrides[CuratrThemeTrait.self] = id
            }
        }
    }
}
