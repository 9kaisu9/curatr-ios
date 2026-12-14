import UIKit
import XCTest
@testable import Curatr

/// A font that isn't bundled, or a name that doesn't match, falls back to the system font with no
/// error, so Curatr's faces are loaded here by name.
final class ThemeFontTests: XCTestCase {
    private let font = ThemeFont.neobrutalism

    /// Reading text is Varela Round, the bold roles Nunito's ExtraBold (a named instance of its
    /// variable font), and the big headings Futura Bold, which ships with iOS (#290).
    func testEveryFaceLoadsAsItsOwnFamily() throws {
        let regular = try XCTUnwrap(UIFont(name: font.regular, size: 16), font.regular)
        let bold = try XCTUnwrap(UIFont(name: font.bold, size: 16), font.bold)
        let heading = try XCTUnwrap(UIFont(name: font.heading, size: 16), font.heading)
        XCTAssertEqual(regular.familyName, "Varela Round")
        XCTAssertEqual(bold.familyName, "Nunito")
        XCTAssertEqual(heading.familyName, "Futura")
        XCTAssertEqual(weight(of: bold), 800, "Nunito's ExtraBold instance")
    }

    /// Both bundled fonts are under the SIL Open Font License, which has to ship with each.
    func testEveryLicenceShipsWithTheApp() throws {
        XCTAssertEqual(font.licences.count, 2)
        for licence in font.licences {
            let url = try XCTUnwrap(Bundle.main.url(forResource: licence, withExtension: "txt"), licence)
            let text = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE Version 1.1"), licence)
        }
    }

    private func weight(of font: UIFont) -> Double {
        let variation = CTFontCopyVariation(font as CTFont) as? [NSNumber: Double] ?? [:]
        // 'wght', the weight axis.
        return variation[NSNumber(value: 0x7767_6874)] ?? 0
    }
}
