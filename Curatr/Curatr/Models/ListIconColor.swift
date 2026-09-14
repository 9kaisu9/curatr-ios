import SwiftUI

/// The fixed palette a List owner picks an Icon's colors from (both its symbol and its
/// background, independently) — curated rather than a free-form color picker, matching every
/// other choice in Curatr being from a fixed set (Field Types, the symbol set itself) rather
/// than open-ended customization. White and black sit alongside the color wheel as the plain,
/// high-contrast pair the wheel itself can't produce.
enum ListIconColor: String, CaseIterable, Identifiable, Equatable, Sendable {
    case white
    case black
    case red
    case orange
    case yellow
    case green
    case teal
    case blue
    case purple
    case pink

    var id: String { rawValue }

    static let defaultIconColor: ListIconColor = .black
    static let defaultBackgroundColor: ListIconColor = .white

    var color: Color {
        switch self {
        case .white: CuratrColor.white
        case .black: CuratrColor.black
        case .red: chromatic(hueDegrees: 0)
        case .orange: chromatic(hueDegrees: 45)
        case .yellow: chromatic(hueDegrees: 90)
        case .green: chromatic(hueDegrees: 135)
        case .teal: chromatic(hueDegrees: 180)
        case .blue: chromatic(hueDegrees: 225)
        case .purple: chromatic(hueDegrees: 270)
        case .pink: chromatic(hueDegrees: 315)
        }
    }

    /// One fixed saturation and brightness, at hues spaced evenly 45° apart across the wheel —
    /// a deliberately symmetric set rather than eight colors picked independently.
    private func chromatic(hueDegrees: Double) -> Color {
        Color(hue: hueDegrees / 360, saturation: 0.55, brightness: 0.8)
    }
}
