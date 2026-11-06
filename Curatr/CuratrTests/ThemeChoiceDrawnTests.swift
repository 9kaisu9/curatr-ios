import XCTest
@testable import Curatr

/// Which theme draws, from what the device stored and whether the signed-in Account has Curatr Pro
/// (#251): a paid theme only while it does, and otherwise the last free choice, never a fixed default.
final class ThemeChoiceDrawnTests: XCTestCase {
    private func drawn(_ stored: String?, lastFree: String? = nil, hasCuratrPro: Bool = false) -> String {
        ThemeChoice.drawn(stored: stored, lastFree: lastFree, hasCuratrPro: hasCuratrPro).id
    }

    func testNothingChosenFollowsTheSystem() {
        XCTAssertEqual(drawn(nil), "system")
    }

    /// An existing device's choice, stored before themes, carries over.
    func testAFreeChoiceDrawsWhetherOrNotTheAccountHasCuratrPro() {
        for id in ["system", "light", "dark"] {
            XCTAssertEqual(drawn(id), id)
            XCTAssertEqual(drawn(id, lastFree: "light", hasCuratrPro: true), id)
        }
    }

    func testAPaidThemeDrawsWhileTheAccountHasCuratrPro() {
        XCTAssertEqual(drawn("flat", lastFree: "light", hasCuratrPro: true), "flat")
    }

    /// A lapse, signing out, or another Account: the last free choice draws, and the paid theme stays
    /// stored for when Curatr Pro comes back.
    func testWithoutCuratrProAPaidThemeGivesWayToTheLastFreeChoice() {
        XCTAssertEqual(drawn("flat", lastFree: "dark"), "dark")
        XCTAssertEqual(drawn("brutalist", lastFree: "light"), "light")
    }

    func testWithNoFreeChoiceEverMadeAPaidThemeGivesWayToFollowSystem() {
        XCTAssertEqual(drawn("smooth"), "system")
    }

    /// A theme removed in an update.
    func testAStoredIDThatNoLongerExistsFallsBackToTheLastFreeChoice() {
        XCTAssertEqual(drawn("neon", lastFree: "dark"), "dark")
        XCTAssertEqual(drawn("neon", lastFree: "dark", hasCuratrPro: true), "dark")
        XCTAssertEqual(drawn("neon"), "system")
    }

    /// The last free choice is only ever a free one; anything else stored there is ignored.
    func testALastFreeChoiceThatIsntFreeOrIsntThereIsIgnored() {
        XCTAssertEqual(drawn("flat", lastFree: "smooth"), "system")
        XCTAssertEqual(drawn("flat", lastFree: "neon"), "system")
    }
}
