import SwiftUI
import XCTest
@testable import Curatr

/// The Appearance an Account picks on its own Profile (CONTEXT.md): Light, Dark or Follow System.
final class AppearanceTests: XCTestCase {
    /// No style of its own is what follows the phone.
    func testFollowSystemAsksForNoStyleOfItsOwn() {
        XCTAssertEqual(Appearance.system.userInterfaceStyle, .unspecified)
        XCTAssertEqual(Appearance.light.userInterfaceStyle, .light)
        XCTAssertEqual(Appearance.dark.userInterfaceStyle, .dark)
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
}
