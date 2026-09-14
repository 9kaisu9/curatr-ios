import SwiftUI

/// The fixed palette a List owner tints a symbol Icon with — curated rather than a free-form
/// color picker, matching every other choice in Curatr being from a fixed set (Field Types,
/// the symbol set itself) rather than open-ended customization.
enum ListIconColor: String, CaseIterable, Identifiable, Equatable, Sendable {
    case red
    case orange
    case yellow
    case green
    case teal
    case blue
    case purple
    case pink

    var id: String { rawValue }

    static let `default`: ListIconColor = .blue

    var color: Color {
        switch self {
        case .red: Color(hex: 0xE0533D)
        case .orange: Color(hex: 0xE8873B)
        case .yellow: Color(hex: 0xE0B93D)
        case .green: Color(hex: 0x4E9A63)
        case .teal: Color(hex: 0x3D9E9E)
        case .blue: Color(hex: 0x3D6FE0)
        case .purple: Color(hex: 0x7A5FD1)
        case .pink: Color(hex: 0xD1608F)
        }
    }
}
