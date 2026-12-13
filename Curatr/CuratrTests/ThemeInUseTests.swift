import SwiftUI
import XCTest
@testable import Curatr

/// Colours, type and drawing all come from Curatr's one look, in the appearance it's drawn in,
/// which a screen never names.
final class ThemeInUseTests: XCTestCase {
    func testColoursComeFromTheLookInEachAppearance() {
        for (scheme, style) in [(ColorScheme.light, UIUserInterfaceStyle.light), (.dark, .dark)] {
            let theme = CuratrTheme.neobrutalism(for: scheme)
            XCTAssertEqual(resolved(CuratrColor.background, in: style), resolved(theme.background, in: style), "\(scheme)")
            XCTAssertEqual(resolved(CuratrColor.mainAction, in: style), resolved(theme.mainAction, in: style), "\(scheme)")
        }
    }

    func testTheLookDrawsInNeobrutalism() {
        XCTAssertEqual(CuratrTheme.neobrutalism(for: .light).drawing, .neobrutalism)
        XCTAssertEqual(CuratrTheme.neobrutalism(for: .dark).drawing, .neobrutalismDark)
    }

    private func resolved(_ color: Color, in style: UIUserInterfaceStyle) -> UIColor {
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    /// Every role is set in Hanken Grotesk, titles and labels in its Bold.
    func testTypeComesFromTheFont() {
        for style in [CuratrTextStyle.heroTitle, .screenTitle, .modalTitle, .sectionTitle, .rowTitle, .button] {
            XCTAssertEqual(style.fontName, "HankenGrotesk-Regular_Bold", "\(style)")
            XCTAssertEqual(style.fontSize, style.size, accuracy: 0.001, "\(style)")
        }
        XCTAssertEqual(CuratrTextStyle.body.fontName, "HankenGrotesk-Regular")
        XCTAssertEqual(CuratrTextStyle.body.fontSize, 16)
    }
}
