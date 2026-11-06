import SwiftUI
import XCTest
@testable import Curatr

/// Every registered theme's colours read on what they sit on, so a theme added to the registry is
/// checked with no new test code. Ratios are WCAG's: 4.5 for text, 3 for supporting text, the
/// label on a filled action, and what's drawn on a Rating (WCAG's bar for large text and icons, and
/// `ListColorPair`'s). Smooth's secondary text, and the white on its main action and error fills,
/// sit between 4 and 4.5, under WCAG AA for small text; Kai kept them as chosen (#251).
final class ThemePaletteTests: XCTestCase {
    private let text = 4.5
    private let supporting = 3.0

    func testTextReadsOnEverythingItSitsOn() {
        for (name, palette) in palettes {
            for ground in [\CuratrTheme.background, \.surface, \.tintedSurface, \.selected] {
                assertContrast(palette, \.text, on: ground, atLeast: text, name)
            }
        }
    }

    func testSecondaryTextReadsOnEverythingItSitsOn() {
        for (name, palette) in palettes {
            for ground in [\CuratrTheme.background, \.surface, \.tintedSurface] {
                assertContrast(palette, \.secondaryText, on: ground, atLeast: supporting, name)
            }
        }
    }

    func testOnColoursReadOnTheirFills() {
        for (name, palette) in palettes {
            assertContrast(palette, \.onMainAction, on: \.mainAction, atLeast: supporting, name)
            assertContrast(palette, \.onError, on: \.error, atLeast: supporting, name)
            assertContrast(palette, \.onRating, on: \.rating, atLeast: supporting, name)
        }
    }

    /// The main action and a destructive one stand out from the page they're on.
    func testActionsStandOutFromThePage() {
        for (name, palette) in palettes {
            for ground in [\CuratrTheme.background, \.surface] {
                assertContrast(palette, \.mainAction, on: ground, atLeast: supporting, name)
                assertContrast(palette, \.error, on: ground, atLeast: supporting, name)
            }
        }
    }

    /// The colours chosen from the prototype (#251), so a slip in a hex code shows here.
    func testThePaidThemesColours() throws {
        let expected: [String: [UInt32]] = [
            // background, surface, tintedSurface, text, secondaryText, faint, border, mainAction,
            // onMainAction, selected, error, onError, rating, onRating
            "brutalist": [0xFFE14D, 0xFFFFFF, 0xFFF0A0, 0x000000, 0x333333, 0x000000, 0x000000, 0x000000,
                          0xFFFFFF, 0xFF7AA8, 0xD40000, 0xFFFFFF, 0x00D1B2, 0x000000],
            "flat": [0x10141C, 0x1C222E, 0x2A3242, 0xF1F4F9, 0x9AA5B8, 0x323B4C, 0x323B4C, 0x5B8CFF,
                     0x0B0F17, 0x2C4478, 0xF87171, 0x10141C, 0xFBBF24, 0x10141C],
            "smooth": [0xF6F1F8, 0xFFFFFF, 0xEFE8F6, 0x2B2533, 0x776E85, 0xE5DDEC, 0xE5DDEC, 0x7C5CFC,
                       0xFFFFFF, 0xE0D6FF, 0xD9385E, 0xFFFFFF, 0xFFB86B, 0x2B2533],
        ]
        let roles: [KeyPath<CuratrTheme, Color>] = [
            \.background, \.surface, \.tintedSurface, \.text, \.secondaryText, \.faint, \.border, \.mainAction,
            \.onMainAction, \.selected, \.error, \.onError, \.rating, \.onRating,
        ]
        for (id, hexes) in expected {
            let choice = try XCTUnwrap(ThemeChoice.withID(id))
            XCTAssertEqual(choice.palettes.count, 1, id)
            let palette = try XCTUnwrap(choice.palettes.first)
            XCTAssertEqual(roles.map { hex(palette[keyPath: $0]) }, hexes, id)
        }
    }

    /// Follow System draws in Light's or Dark's colours, and those stay today's.
    func testTheFreeChoicesDrawInTodaysColours() throws {
        let surfaces = try ["system", "light", "dark"].map { id in
            try XCTUnwrap(ThemeChoice.withID(id)).palettes.map { hex($0.surface) }
        }
        XCTAssertEqual(surfaces, [[0xFFFFFF, 0x27231D], [0xFFFFFF], [0x27231D]])
    }

    // MARK: - Helpers

    private var palettes: [(String, CuratrTheme)] {
        ThemeChoice.all.flatMap { choice in
            choice.palettes.enumerated().map { ("\(choice.id) #\($0.offset)", $0.element) }
        }
    }

    private func assertContrast(
        _ palette: CuratrTheme,
        _ foreground: KeyPath<CuratrTheme, Color>,
        on ground: KeyPath<CuratrTheme, Color>,
        atLeast minimum: Double,
        _ name: String,
        line: UInt = #line
    ) {
        let ratio = contrast(palette[keyPath: foreground], palette[keyPath: ground])
        XCTAssertGreaterThanOrEqual(
            ratio, minimum,
            "\(name): \(foreground) on \(ground) is \(String(format: "%.2f", ratio))",
            line: line
        )
    }

    private func contrast(_ a: Color, _ b: Color) -> Double {
        let (first, second) = (luminance(a), luminance(b))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private func luminance(_ color: Color) -> Double {
        let value = hex(color)
        return StatusBarColor.luminance(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    private func hex(_ color: Color) -> UInt32 {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
