import SwiftUI
import XCTest
@testable import Curatr

/// Every role gives the colour its theme says, whichever appearance the screen is in. The hex codes
/// are the palettes as they were chosen (#240's Charcoal; the light colours as they've always been).
final class CuratrColorAppearanceTests: XCTestCase {
    private let roles: [(name: String, color: Color, light: UInt32, dark: UInt32)] = [
        ("background", CuratrColor.background, 0xF5F3ED, 0x141414),
        ("surface", CuratrColor.surface, 0xFFFFFF, 0x1F1F1F),
        ("tintedSurface", CuratrColor.tintedSurface, 0xEFE9DE, 0x262626),
        ("text", CuratrColor.text, 0x000000, 0xF2F2F2),
        ("secondaryText", CuratrColor.secondaryText, 0x666666, 0xA3A3A3),
        ("faint", CuratrColor.faint, 0xD9D9D9, 0x3D3D3D),
        ("border", CuratrColor.border, 0x000000, 0x6B6B6B),
        ("mainAction", CuratrColor.mainAction, 0x000000, 0xF2F2F2),
        ("onMainAction", CuratrColor.onMainAction, 0xFFFFFF, 0x141414),
        ("selected", CuratrColor.selected, 0xDCD0B9, 0x4D4D4D),
        ("error", CuratrColor.error, 0xDC2626, 0xF87171),
        ("onError", CuratrColor.onError, 0xFFFFFF, 0x141414),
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

    func testEveryRoleGivesCharcoalInDark() {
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
