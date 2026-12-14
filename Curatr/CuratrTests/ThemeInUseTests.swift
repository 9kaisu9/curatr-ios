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

    /// Three voices (#290): Futura headings, Nunito names, buttons and chips, Varela Round reading text.
    func testEachRoleIsSetInItsVoice() {
        for style in [CuratrTextStyle.heroTitle, .screenTitle, .modalTitle, .sectionTitle] {
            XCTAssertEqual(style.fontName, "Futura-Bold", "\(style)")
        }
        for style in [CuratrTextStyle.rowTitle, .button, .control] {
            XCTAssertEqual(style.fontName, "Nunito-ExtraBold", "\(style)")
        }
        for style in [CuratrTextStyle.body, .secondary, .caption] {
            XCTAssertEqual(style.fontName, "VarelaRound-Regular", "\(style)")
        }
    }

    /// Every role is set 12% bigger than its size on the scale (#290).
    func testTypeIsSetTwelvePercentBigger() {
        XCTAssertEqual(CuratrTextStyle.heroTitle.fontSize, 33.6, accuracy: 0.001)
        XCTAssertEqual(CuratrTextStyle.screenTitle.fontSize, 24.64, accuracy: 0.001)
        XCTAssertEqual(CuratrTextStyle.body.fontSize, 17.92, accuracy: 0.001)
        XCTAssertEqual(CuratrTextStyle.caption.fontSize, 13.44, accuracy: 0.001)
    }

    /// Icon buttons grow with the text: a 45pt face with a 19pt symbol, up from 40 and the default
    /// 17 (#290).
    func testIconButtonsGrowWithTheText() {
        XCTAssertEqual(CuratrIconFace.size, 45)
        XCTAssertEqual(CuratrIconFace.symbolSize, 19)
    }

    /// Only the big headings are set tight, like a poster; everything else keeps the font's own spacing.
    func testOnlyHeadingsAreSetTight() {
        for style in CuratrTextStyle.allCases {
            let heading = [.heroTitle, .screenTitle, .modalTitle, .sectionTitle].contains(style)
            XCTAssertEqual(style.tracking, heading ? -0.8 : 0, "\(style)")
        }
    }
}
