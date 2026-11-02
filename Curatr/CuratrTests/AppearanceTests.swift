import XCTest
@testable import Curatr

final class AppearanceTests: XCTestCase {
    /// No scheme asked for is what follows the phone.
    func testFollowSystemAsksForNoSchemeOfItsOwn() {
        XCTAssertNil(Appearance.system.colorScheme)
        XCTAssertEqual(Appearance.light.colorScheme, .light)
        XCTAssertEqual(Appearance.dark.colorScheme, .dark)
    }

    func testTheChoicesReadInTheOrderTheyreOffered() {
        XCTAssertEqual(Appearance.allCases.map(\.title), ["Light", "Dark", "Follow System"])
    }

    /// What's stored outlives any release, so these spellings can't change.
    func testStoredSpellings() {
        XCTAssertEqual(Appearance(rawValue: "system"), .system)
        XCTAssertEqual(Appearance(rawValue: "light"), .light)
        XCTAssertEqual(Appearance(rawValue: "dark"), .dark)
    }
}
