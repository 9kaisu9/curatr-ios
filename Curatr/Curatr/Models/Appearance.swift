import SwiftUI

/// Whether Curatr draws light, dark, or as the phone does (CONTEXT.md, Appearance). Kept on the
/// device, not the Account, and free to every Account.
enum Appearance: String, CaseIterable, Identifiable {
    case light
    case dark
    case system

    /// Where the choice is stored, in `UserDefaults`.
    static let storageKey = "appearance"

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
