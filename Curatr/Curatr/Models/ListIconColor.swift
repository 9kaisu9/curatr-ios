import SwiftUI

/// The fixed palette a List owner picks an Icon's colors from (both its symbol and its
/// background, independently) — curated rather than a free-form color picker, matching every
/// other choice in Curatr being from a fixed set (Field Types, the symbol set itself) rather
/// than open-ended customization.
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

    static let defaultIconColor: ListIconColor = .blue
    static let defaultBackgroundColor: ListIconColor = .yellow

    /// One fixed saturation and brightness, at hues spaced evenly 45° apart in `allCases`'
    /// declared order — a deliberately symmetric set rather than eight colors picked
    /// independently.
    var color: Color {
        Color(hue: hueDegrees / 360, saturation: 0.55, brightness: 0.8)
    }

    private var hueDegrees: Double {
        switch self {
        case .red: 0
        case .orange: 45
        case .yellow: 90
        case .green: 135
        case .teal: 180
        case .blue: 225
        case .purple: 270
        case .pink: 315
        }
    }
}
