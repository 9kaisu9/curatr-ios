import SwiftUI
import XCTest
@testable import Curatr

/// The Appearance an Account picks on its own Profile (CONTEXT.md): Light, Dark or Follow System.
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

    /// What's stored outlives any release, and is where #240 and #251 kept the same choice, so these
    /// spellings can't change.
    func testStoredSpellings() {
        XCTAssertEqual(Appearance.storageKey, "appearance")
        XCTAssertEqual(Appearance(rawValue: "system"), .system)
        XCTAssertEqual(Appearance(rawValue: "light"), .light)
        XCTAssertEqual(Appearance(rawValue: "dark"), .dark)
    }

    /// Follow System until chosen otherwise, and for what a device stored under #251 that's no longer
    /// a choice (a paid theme's ID).
    func testNothingOrAnUnknownStoredChoiceFollowsTheSystem() {
        XCTAssertEqual(Appearance(stored: nil), .system)
        XCTAssertEqual(Appearance(stored: "brutalist"), .system)
        XCTAssertEqual(Appearance(stored: "dark"), .dark)
    }
}
