import SwiftUI
import XCTest
@testable import Curatr

/// Colours, type and drawing all come from the theme in use, which a screen never names.
final class ThemeInUseTests: XCTestCase {
    func testEveryColourComesFromTheThemeInUse() {
        XCTAssertEqual(hex(of: CuratrColor.background, theme: "system", style: .light), 0xFFF7E8)
        XCTAssertEqual(hex(of: CuratrColor.mainAction, theme: "system", style: .dark), 0xFFDC58)
    }

    /// The colours resolve the same way inside SwiftUI, from the environment a screen is drawn in.
    func testTheEnvironmentCarriesTheThemeToEveryColour() {
        var environment = EnvironmentValues()
        environment.curatrThemeChoice = "system"
        let resolved = CuratrColor.selected.resolve(in: environment)
        XCTAssertEqual(Double(resolved.blue), 1, accuracy: 0.01)
        XCTAssertEqual(Double(resolved.green), Double(0xB9) / 255, accuracy: 0.01)
    }

    func testTheDrawingComesFromTheThemeInUse() {
        XCTAssertEqual(CuratrTheme.resolved(for: .dark, choice: "system", override: nil).drawing, .neobrutalism)
    }

    /// Every role is set in Hanken Grotesk, titles in its Bold at their own size.
    func testTypeComesFromTheThemesFont() throws {
        let theme = try XCTUnwrap(ThemeChoice.all.first)
        for style in [CuratrTextStyle.heroTitle, .screenTitle, .modalTitle, .sectionTitle] {
            XCTAssertEqual(style.fontName(in: theme), "HankenGrotesk-Regular_Bold", "\(style)")
            XCTAssertEqual(style.size(in: theme), style.size, accuracy: 0.001, "\(style)")
        }
        XCTAssertEqual(CuratrTextStyle.rowTitle.fontName(in: theme), "HankenGrotesk-Regular_Bold")
        XCTAssertEqual(CuratrTextStyle.button.fontName(in: theme), "HankenGrotesk-Regular_Bold")
        XCTAssertEqual(CuratrTextStyle.body.fontName(in: theme), "HankenGrotesk-Regular")
        XCTAssertEqual(CuratrTextStyle.body.size(in: theme), 16)
    }

    /// An ID the registry doesn't know draws as the default rather than crashing.
    func testAnUnknownThemeDrawsAsTheDefault() {
        XCTAssertEqual(hex(of: CuratrColor.surface, theme: "neon", style: .dark), 0xFFFFFF)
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
