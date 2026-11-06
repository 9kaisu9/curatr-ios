import SwiftUI
import XCTest
@testable import Curatr

/// Every role gives the colour its theme says, whichever appearance the screen is in. The hex codes
/// are the palettes as they were chosen (Espresso; the light colours as they've always been).
final class CuratrColorAppearanceTests: XCTestCase {
    private let roles: [(name: String, color: Color, light: UInt32, dark: UInt32)] = [
        ("background", CuratrColor.background, 0xF5F3ED, 0x1B1814),
        ("surface", CuratrColor.surface, 0xFFFFFF, 0x27231D),
        // Today a control at rest is the surface's colour; a borderless look may part them.
        ("atRest", CuratrColor.atRest, 0xFFFFFF, 0x27231D),
        ("tintedSurface", CuratrColor.tintedSurface, 0xEFE9DE, 0x2F2A23),
        ("text", CuratrColor.text, 0x000000, 0xF5F3ED),
        ("secondaryText", CuratrColor.secondaryText, 0x666666, 0xAFA89C),
        ("faint", CuratrColor.faint, 0xD9D9D9, 0x4A443A),
        ("border", CuratrColor.border, 0x000000, 0xF5F3ED),
        ("mainAction", CuratrColor.mainAction, 0x000000, 0xF5F3ED),
        ("onMainAction", CuratrColor.onMainAction, 0xFFFFFF, 0x1B1814),
        ("selected", CuratrColor.selected, 0xDCD0B9, 0x5C4F3A),
        ("error", CuratrColor.error, 0xDC2626, 0xF87171),
        ("onError", CuratrColor.onError, 0xFFFFFF, 0x1B1814),
        // Amber is amber in both, so what's on it stays dark in both.
        ("rating", CuratrColor.rating, 0xF7B15B, 0xF7B15B),
        ("onRating", CuratrColor.onRating, 0x000000, 0x000000),
        ("scrim", CuratrColor.scrim, 0x000000, 0x000000),
    ]

    func testEveryRoleGivesTodaysColourInLight() {
        for role in roles {
            XCTAssertEqual(hex(of: role.color, in: .light), role.light, role.name)
        }
    }

    func testEveryRoleGivesEspressoInDark() {
        for role in roles {
            XCTAssertEqual(hex(of: role.color, in: .dark), role.dark, role.name)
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
