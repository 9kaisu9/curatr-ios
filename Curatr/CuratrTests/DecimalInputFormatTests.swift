import XCTest
@testable import Curatr

/// The decimal keypad offers whichever separator the keyboard's language uses, which needn't be the
/// one the region formats numbers with — a German region on an English keyboard types "7.1" where
/// the format expects "7,1". Either must read as 7.1.
final class DecimalInputFormatTests: XCTestCase {
    private let german = Locale(identifier: "de_DE")
    private let american = Locale(identifier: "en_US")

    func testAPointAndACommaAreBothADecimalSeparatorWhateverTheRegion() throws {
        for locale in [german, american] {
            let format = DecimalInputFormat(fractionLength: 1, locale: locale)
            XCTAssertEqual(try format.parseStrategy.parse("7.1"), 7.1, "\(locale.identifier)")
            XCTAssertEqual(try format.parseStrategy.parse("7,1"), 7.1, "\(locale.identifier)")
        }
    }

    func testAWholeNumberNeedsNoSeparator() throws {
        XCTAssertEqual(try DecimalInputFormat(fractionLength: nil, locale: german).parseStrategy.parse("150"), 150)
    }

    func testANegativeNumberKeepsItsSign() throws {
        XCTAssertEqual(try DecimalInputFormat(fractionLength: nil, locale: german).parseStrategy.parse("-2,5"), -2.5)
    }

    func testSurroundingSpaceIsIgnored() throws {
        XCTAssertEqual(try DecimalInputFormat(fractionLength: nil, locale: american).parseStrategy.parse(" 3.5 "), 3.5)
    }

    func testTextThatIsntANumberIsRefused() {
        let strategy = DecimalInputFormat(fractionLength: nil, locale: american).parseStrategy
        for text in ["", "abc", "7.1.2", "7,1.2", "."] {
            XCTAssertThrowsError(try strategy.parse(text), text)
        }
    }

    func testAValueIsShownInTheRegionsOwnStyleToItsFractionLength() {
        XCTAssertEqual(DecimalInputFormat(fractionLength: 1, locale: german).format(7.1), "7,1")
        XCTAssertEqual(DecimalInputFormat(fractionLength: 1, locale: american).format(7), "7.0")
    }

    /// A shown value is read back whenever the field loses focus, so it must read as itself: with
    /// grouping, a German 1234 would show as "1.234" and come back as 1.234.
    func testWhatIsShownReadsBackAsTheSameValue() throws {
        for locale in [german, american] {
            let format = DecimalInputFormat(fractionLength: nil, locale: locale)
            for value in [1234.5, 1_000_000, 0.25, -42] {
                XCTAssertEqual(try format.parseStrategy.parse(format.format(value)), value, "\(locale.identifier) \(value)")
            }
        }
    }
}
