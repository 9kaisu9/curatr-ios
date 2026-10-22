import XCTest

/// One List's Entries on a map (#157): the List / Map toggle on a List that uses Places, its pins and
/// Entry card, and the count of Entries without a Place.
final class ListMapTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testAListWithoutPlacesHasNoMap() {
        app.openList("Books I've Read")
        XCTAssertFalse(app.buttons["Show as Map"].exists)
    }

    func testAPinOpensItsEntryAndEntriesWithoutAPlaceAreCounted() {
        app.openList("Coffee Spots")
        CuratrUITour.screenshot("list-with-map-toggle")
        app.buttons["Show as Map"].tap()

        let notice = app.buttons["1 Entry has no Place"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "the Entry without a Place isn't counted")
        let pin = app.buttons["Monmouth Coffee"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "no pin for an Entry with a Place")
        XCTAssertFalse(app.buttons["The cart by the canal"].exists, "an Entry without a Place has a pin")
        CuratrUITour.screenshot("list-map")

        pin.tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monmouth Coffee'")).matching(NSPredicate(format: "label CONTAINS '9.0'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "tapping a pin didn't show its Entry's card")
        XCTAssertTrue(notice.exists, "the count hid behind the card")
        CuratrUITour.screenshot("list-map-card")
        card.tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5), "the card didn't open its Entry")
    }

    func testTheMapShowsOnlyWhatTheSearchLetsThrough() {
        app.openList("Coffee Spots")
        app.buttons["Show as Map"].tap()
        XCTAssertTrue(app.buttons["Kaffeine"].firstMatch.waitForExistence(timeout: 5))

        let search = app.textFields["Search by Name or Place"]
        search.tap()
        search.typeText("monmouth\n")

        XCTAssertTrue(app.buttons["Kaffeine"].firstMatch.waitForNonExistence(timeout: 5), "search didn't narrow the pins")
        XCTAssertTrue(app.buttons["Monmouth Coffee"].firstMatch.exists)
        XCTAssertFalse(app.buttons["1 Entry has no Place"].exists, "an Entry the search hides is still counted")
    }

    /// Remembering the mode per List across relaunch is `EntryQueryStoreTests`' to show: the Debug
    /// build's fixture Lists get new IDs every launch, so nothing per List survives one here.
    func testTheCountGoesBackToTheList() {
        app.openList("Coffee Spots")
        app.buttons["Show as Map"].tap()
        let notice = app.buttons["1 Entry has no Place"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))

        notice.tap()
        XCTAssertTrue(app.buttons["Show as Map"].waitForExistence(timeout: 5), "the count didn't go back to the list")
        XCTAssertTrue(app.staticTexts["The cart by the canal"].exists)
    }
}
