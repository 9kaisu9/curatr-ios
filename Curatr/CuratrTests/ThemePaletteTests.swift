import SwiftUI
import XCTest
@testable import Curatr

/// Every registered theme's colours read on what they sit on, so a theme added to the registry is
/// checked with no new test code. Ratios are WCAG's: 4.5 for text, 3 for supporting text, the
/// label on a filled action, and what's drawn on a Rating (WCAG's bar for large text and icons, and
/// `ListColorPair`'s). 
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

    /// The main action and a destructive one stand out from the page they're on: by their fill, or,
    /// in a theme that borders its controls, by a border that does.
    func testActionsStandOutFromThePage() {
        for (name, palette) in palettes {
            for ground in [\CuratrTheme.background, \.surface] {
                let outlined = palette.drawing.borderWidth >= 1
                assertContrast(palette, outlined ? \.border : \.mainAction, on: ground, atLeast: supporting, name)
                assertContrast(palette, \.error, on: ground, atLeast: supporting, name)
            }
        }
    }

    /// Neobrutalism's colours, after neobrutalism.com's light palette, so a slip in a hex code
    /// shows here.
    func testNeobrutalismsColours() throws {
        let palette = try XCTUnwrap(ThemeChoice.all.first?.palettes.first)
        let roles: [KeyPath<CuratrTheme, Color>] = [
            \.background, \.surface, \.atRest, \.tintedSurface, \.text, \.secondaryText, \.faint, \.border,
            \.mainAction, \.onMainAction, \.selected, \.error, \.onError, \.rating, \.onRating, \.scrim,
        ]
        XCTAssertEqual(roles.map { hex(palette[keyPath: $0]) }, [
            0xFFF7E8, 0xFFFFFF, 0xFFFFFF, 0xFFE7A3, 0x000000, 0x6B6355, 0xEFE7D6, 0x000000,
            0xFFDC58, 0x000000, 0x74B9FF, 0xE63946, 0xFFFFFF, 0xFF90E8, 0x000000, 0x000000,
        ])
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
