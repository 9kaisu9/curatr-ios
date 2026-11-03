import CoreLocation
import XCTest

/// Sorting a List by distance from the phone (#156), standing at Borough Market, where Monmouth Coffee
/// is nearest of the fixtures.
final class DistanceSortTests: XCTestCase {
    private var app: XCUIApplication!

    /// Each test starts with location access undecided, so choosing Distance asks for it.
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 51.5055, longitude: -0.0910))
        app = CuratrUITour.launchSignedIn()
        app.resetAuthorizationStatus(for: .location)
        app = CuratrUITour.launchSignedIn()
    }

    func testDistanceIsOfferedOnlyOnAListThatUsesPlaces() {
        app.openList("Books I've Read")
        app.buttons["Sort and Filter"].tap()
        app.buttons["+ Sort By"].tap()
        XCTAssertTrue(app.buttons["Name"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Distance"].exists)
    }

    func testSortingByDistanceOrdersNearestFirstWithEntriesWithoutAPlaceLast() {
        app.openList("Coffee Spots")
        sortByDistance()
        // The prompt can take a few seconds to come up, longer than `allowLocationIfAsked` waits;
        // left unanswered, there's never a fix to sort by.
        XCTAssertTrue(CuratrUITour.locationPrompt.waitForExistence(timeout: 10), "choosing Distance didn't ask for location")
        CuratrUITour.answerLocationPrompt(.allowWhileUsing)
        XCTAssertTrue(app.staticTexts["Nearest first"].waitForExistence(timeout: 5))
        app.buttons["Apply"].tap()

        let names = ["Monmouth Coffee", "Prufrock Coffee", "Kaffeine", "The cart by the canal"]
        let rows = names.map { app.staticTexts[$0] }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 10))
        // The list settles into distance order once the fix lands.
        let ordered = expectation(for: NSPredicate { _, _ in
            zip(rows, rows.dropFirst()).allSatisfy { $0.frame.minY < $1.frame.minY }
        }, evaluatedWith: nil)
        let result = XCTWaiter().wait(for: [ordered], timeout: 10)
        CuratrUITour.screenshot("distance-sort")
        XCTAssertEqual(result, .completed, "the List never settled into distance order")
    }

    func testRefusedLocationExplainsWhyAndPointsToSettings() {
        app.openList("Coffee Spots")
        sortByDistance()
        XCTAssertTrue(CuratrUITour.locationPrompt.waitForExistence(timeout: 10), "choosing Distance didn't ask for location")
        CuratrUITour.answerLocationPrompt(.dontAllow)
        XCTAssertTrue(app.staticTexts["Distance needs your location. Until it's allowed, the other sorts order this List."].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("distance-sort-refused-sheet")
        app.buttons["Apply"].tap()

        XCTAssertTrue(app.staticTexts["Distance needs your location"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        XCTAssertTrue(app.staticTexts["Prufrock Coffee"].exists, "the List emptied rather than falling back")
        CuratrUITour.screenshot("distance-sort-refused")
    }

    private func sortByDistance() {
        app.buttons["Sort and Filter"].tap()
        app.buttons["+ Sort By"].tap()
        app.buttons["Distance"].tap()
    }
}
