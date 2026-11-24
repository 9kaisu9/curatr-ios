import SwiftUI
import XCTest
@testable import Curatr

/// Colours, type and drawing all come from Curatr's one look, which a screen never names.
final class ThemeInUseTests: XCTestCase {
    func testColoursComeFromTheLook() {
        XCTAssertEqual(CuratrColor.background, CuratrTheme.neobrutalism.background)
        XCTAssertEqual(CuratrColor.mainAction, CuratrTheme.neobrutalism.mainAction)
    }

    func testTheLookDrawsInNeobrutalism() {
        XCTAssertEqual(CuratrTheme.neobrutalism.drawing, .neobrutalism)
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
