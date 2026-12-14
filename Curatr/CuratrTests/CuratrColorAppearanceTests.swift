import SwiftUI
import XCTest
@testable import Curatr

/// Every role gives Neobrutalism's colour for the appearance it's drawn in (#289): light exactly as
/// before dark mode came back, and dark on a black page.
final class CuratrColorAppearanceTests: XCTestCase {
    private let roles: [(name: String, color: Color, light: UInt32, dark: UInt32)] = [
        ("background", CuratrColor.background, 0xFFF7E8, 0x000000),
        ("surface", CuratrColor.surface, 0xFFFFFF, 0x1C1C1C),
        ("atRest", CuratrColor.atRest, 0xFFFFFF, 0x1C1C1C),
        ("button", CuratrColor.button, 0xFFFFFF, 0xFFFFFF),
        ("onButton", CuratrColor.onButton, 0x000000, 0x000000),
        ("buttonBorder", CuratrColor.buttonBorder, 0x000000, 0x000000),
        ("cardButton", CuratrColor.cardButton, 0xFFFFFF, 0x000000),
        ("tintedSurface", CuratrColor.tintedSurface, 0xFFE7A3, 0x2E2810),
        ("text", CuratrColor.text, 0x000000, 0xFFFFFF),
        ("secondaryText", CuratrColor.secondaryText, 0x6B6355, 0xA3A3A3),
        ("faint", CuratrColor.faint, 0xEFE7D6, 0x333333),
        ("border", CuratrColor.border, 0x000000, 0xA0A0A0),
        ("mainAction", CuratrColor.mainAction, 0xFFDC58, 0xFFDC58),
        ("onMainAction", CuratrColor.onMainAction, 0x000000, 0x000000),
        ("selected", CuratrColor.selected, 0x74B9FF, 0x2F6FB5),
        ("switchedOn", CuratrColor.switchedOn, 0xC8C8C8, 0x4A4A4A),
        ("error", CuratrColor.error, 0xE63946, 0xE63946),
        ("onError", CuratrColor.onError, 0xFFFFFF, 0xFFFFFF),
        ("rating", CuratrColor.rating, 0xFF90E8, 0xFF90E8),
        ("onRating", CuratrColor.onRating, 0x000000, 0x000000),
        ("scrim", CuratrColor.scrim, 0x000000, 0x000000),
    ]

    func testEveryRoleGivesItsColourInLightAndInDark() {
        for role in roles {
            XCTAssertEqual(hex(of: role.color, in: .light), role.light, "\(role.name) light")
            XCTAssertEqual(hex(of: role.color, in: .dark), role.dark, "\(role.name) dark")
        }
    }

    /// A theme's own colours are fixed, so what reads one gets the appearance it asked for, whatever
    /// it's drawn in (a List's ground, under content that stays light).
    func testAThemesColoursDontChangeWithWhereTheyreDrawn() {
        XCTAssertEqual(hex(of: CuratrTheme.neobrutalism(for: .dark).background, in: .light), 0x000000)
        XCTAssertEqual(hex(of: CuratrTheme.neobrutalism(for: .light).background, in: .dark), 0xFFF7E8)
    }

    private func hex(of color: Color, in style: UIUserInterfaceStyle) -> UInt32 {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
