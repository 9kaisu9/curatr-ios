import SwiftUI
import XCTest
@testable import Curatr

/// Every role gives Neobrutalism's colour, whichever appearance the phone is in: it's one look, day
/// and night.
final class CuratrColorAppearanceTests: XCTestCase {
    private let roles: [(name: String, color: Color, hex: UInt32)] = [
        ("background", CuratrColor.background, 0xFFF7E8),
        ("surface", CuratrColor.surface, 0xFFFFFF),
        ("atRest", CuratrColor.atRest, 0xFFFFFF),
        ("tintedSurface", CuratrColor.tintedSurface, 0xFFE7A3),
        ("text", CuratrColor.text, 0x000000),
        ("secondaryText", CuratrColor.secondaryText, 0x6B6355),
        ("faint", CuratrColor.faint, 0xEFE7D6),
        ("border", CuratrColor.border, 0x000000),
        ("mainAction", CuratrColor.mainAction, 0xFFDC58),
        ("onMainAction", CuratrColor.onMainAction, 0x000000),
        ("selected", CuratrColor.selected, 0x74B9FF),
        ("error", CuratrColor.error, 0xE63946),
        ("onError", CuratrColor.onError, 0xFFFFFF),
        ("rating", CuratrColor.rating, 0xFF90E8),
        ("onRating", CuratrColor.onRating, 0x000000),
        ("scrim", CuratrColor.scrim, 0x000000),
    ]

    func testEveryRoleGivesNeobrutalismsColourInLightAndDark() {
        for role in roles {
            for style in [UIUserInterfaceStyle.light, .dark] {
                XCTAssertEqual(hex(of: role.color, in: style), role.hex, "\(role.name) \(style.rawValue)")
            }
        }
    }

    private func hex(of color: Color, in style: UIUserInterfaceStyle) -> UInt32 {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
