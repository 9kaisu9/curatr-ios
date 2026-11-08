import SwiftUI
import XCTest
@testable import Curatr

/// Colours, type and drawing all come from the theme in use, which a screen never names: a change
/// of theme redraws every screen as it is (#251).
final class ThemeInUseTests: XCTestCase {
    func testEveryColourComesFromTheThemeInUse() {
        XCTAssertEqual(hex(of: CuratrColor.background, theme: "brutalist", style: .light), 0xFFE14D)
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "flat", style: .light), 0x1C222E)
        XCTAssertEqual(hex(of: CuratrColor.atRest, theme: "flat", style: .light), 0x2A3242)
        XCTAssertEqual(hex(of: CuratrColor.mainAction, theme: "smooth", style: .dark), 0x7C5CFC)
    }

    /// A paid theme is one look, whatever the phone is.
    func testAPaidThemeIgnoresThePhonesAppearance() {
        XCTAssertEqual(
            hex(of: CuratrColor.text, theme: "flat", style: .light),
            hex(of: CuratrColor.text, theme: "flat", style: .dark)
        )
    }

    func testFollowSystemAndTheFreeChoicesDrawAsBefore() {
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "system", style: .light), 0xFFFFFF)
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "system", style: .dark), 0x27231D)
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "light", style: .dark), 0xFFFFFF)
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "dark", style: .light), 0x27231D)
    }

    /// The colours resolve the same way inside SwiftUI, from the environment a screen is drawn in.
    func testTheEnvironmentCarriesTheThemeToEveryColour() {
        var environment = EnvironmentValues()
        environment.curatrThemeChoice = "brutalist"
        let resolved = CuratrColor.selected.resolve(in: environment)
        XCTAssertEqual(resolved.red, 1, accuracy: 0.01)
        XCTAssertEqual(Double(resolved.green), Double(0x7A) / 255, accuracy: 0.01)
    }

    func testTheDrawingComesFromTheThemeInUse() {
        XCTAssertEqual(CuratrTheme.resolved(for: .light, choice: "brutalist", override: nil).drawing, .brutalist)
        XCTAssertEqual(CuratrTheme.resolved(for: .dark, choice: "system", override: nil).drawing, .today)
        XCTAssertEqual(CuratrTheme.resolved(for: .dark, choice: "system", override: nil).surface, CuratrTheme.dark.surface)
    }

    /// The type comes from the theme's font, at its size.
    func testTypeComesFromTheThemesFont() throws {
        let flat = try XCTUnwrap(ThemeChoice.withID("flat"))
        XCTAssertEqual(CuratrTextStyle.rowTitle.fontName(in: flat), "Poppins-Bold")
        XCTAssertEqual(CuratrTextStyle.body.fontName(in: flat), "Poppins-Regular")
        XCTAssertEqual(CuratrTextStyle.body.size(in: flat), 16 * 0.94, accuracy: 0.001)
        let light = try XCTUnwrap(ThemeChoice.withID("light"))
        XCTAssertEqual(CuratrTextStyle.heroTitle.fontName(in: light), "Muli-Bold")
        XCTAssertEqual(CuratrTextStyle.heroTitle.size(in: light), 30)
    }

    /// An ID the registry doesn't know draws as Follow System rather than crashing.
    func testAnUnknownThemeDrawsAsFollowSystem() {
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "neon", style: .dark), 0x27231D)
    }

    private func hex(of color: Color, theme: String, style: UIUserInterfaceStyle) -> UInt32 {
        let traits = UITraitCollection { traits in
            traits.userInterfaceStyle = style
            traits[CuratrThemeTrait.self] = theme
        }
        let resolved = UIColor(color).resolvedColor(with: traits)
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
