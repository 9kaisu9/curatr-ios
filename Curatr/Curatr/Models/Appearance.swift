import SwiftUI

/// Whether Curatr draws light, dark, or as the phone does (CONTEXT.md, Appearance): Follow System
/// until chosen otherwise. Kept on the device, not the Account, and free to every Account.
enum Appearance: String, CaseIterable, Identifiable {
    case light
    case dark
    case system

    /// Where the choice is stored, in `UserDefaults`: where #240's Appearance and #251's theme kept
    /// it, so a device that chose Light or Dark then keeps it.
    static let storageKey = "appearance"

    /// The stored choice; Follow System for none, or for one that's no longer offered.
    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .system
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .light: "Light"
        case .dark: "Dark"
        case .system: "Follow System"
        }
    }

    /// What to ask SwiftUI for; `nil` leaves it to the phone.
    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

/// Holds the app to the chosen Appearance, following a change at once. What the system draws (date
/// pickers, the keyboard, alerts) and `CuratrColor` both follow it, so they always agree. A modifier
/// rather than `@AppStorage` on the `App`, which doesn't redraw when the choice changes.
///
/// It sets the windows' own style rather than `preferredColorScheme`, which, once it had asked for
/// Light or Dark, didn't let go again for Follow System under `StatusBarHost`'s root.
struct AppearanceModifier: ViewModifier {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    func body(content: Content) -> some View {
        content.onChange(of: appearance, initial: true) { _, appearance in
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            for window in windows {
                window.overrideUserInterfaceStyle = appearance.userInterfaceStyle
            }
        }
    }
}

extension Appearance {
    /// The window's style; `.unspecified` follows the phone.
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: .unspecified
        }
    }
}
