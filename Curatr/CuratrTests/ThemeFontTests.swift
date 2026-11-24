import UIKit
import XCTest
@testable import Curatr

/// A font that isn't bundled, or a name that doesn't match, falls back to the system font with no
/// error, so Curatr's faces are loaded here by name.
final class ThemeFontTests: XCTestCase {
    private let font = ThemeFont.neobrutalism

    /// Hanken Grotesk is a variable font, whose Regular and Bold are named instances: each must load
    /// as Hanken Grotesk, at its own weight.
    func testBothFacesLoad() throws {
        let regular = try XCTUnwrap(UIFont(name: font.regular, size: 16), font.regular)
        let bold = try XCTUnwrap(UIFont(name: font.bold, size: 16), font.bold)
        XCTAssertEqual(regular.familyName, "Hanken Grotesk")
        XCTAssertEqual(bold.familyName, "Hanken Grotesk")
        XCTAssertGreaterThan(weight(of: bold), weight(of: regular))
    }

    /// The font is under the SIL Open Font License, which has to ship with it.
    func testTheLicenceShipsWithTheApp() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: font.licence, withExtension: "txt"), font.licence)
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE Version 1.1"))
    }

    private func weight(of font: UIFont) -> Double {
        let variation = CTFontCopyVariation(font as CTFont) as? [NSNumber: Double] ?? [:]
        // 'wght', the weight axis.
        return variation[NSNumber(value: 0x7767_6874)] ?? 0
    }
}
