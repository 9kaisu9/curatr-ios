import UIKit
import XCTest
@testable import Curatr

/// A font that isn't bundled, or a name that doesn't match the file's own, falls back to the
/// system font with no error, so every registered theme's fonts are loaded here by name.
final class ThemeFontTests: XCTestCase {
    func testEveryThemesRegularAndBoldLoad() {
        for choice in ThemeChoice.all {
            for name in [choice.font.regular, choice.font.bold] {
                let font = UIFont(name: name, size: 16)
                XCTAssertNotNil(font, "\(choice.id): \(name)")
                XCTAssertEqual(font?.fontName, name, choice.id)
            }
            XCTAssertNotEqual(choice.font.regular, choice.font.bold, choice.id)
        }
    }

    /// Each font is under the SIL Open Font License, which has to ship with it.
    func testEveryThemesFontLicenceShipsWithTheApp() throws {
        for choice in ThemeChoice.all {
            let url = try XCTUnwrap(
                Bundle.main.url(forResource: choice.font.licence, withExtension: "txt"),
                "\(choice.id): \(choice.font.licence)"
            )
            let text = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE Version 1.1"), choice.id)
        }
    }

    /// The sizes chosen from the prototype, where each font's own size reads like Muli's.
    func testSizeFactors() {
        XCTAssertEqual(ThemeChoice.all.map(\.font.sizeFactor), [1, 1, 1, 0.92, 0.94, 1])
    }

    /// Light, Dark and Follow System stay today's look, in Muli.
    func testTheFreeChoicesKeepMuli() {
        for choice in ThemeChoice.all where !choice.isPaid {
            XCTAssertEqual(choice.font.regular, "Muli-Regular", choice.id)
            XCTAssertEqual(choice.font.bold, "Muli-Bold", choice.id)
        }
    }
}
