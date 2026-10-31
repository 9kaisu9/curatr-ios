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

    func testAnEntrysMapShowsItOnTheListsMap() {
        app.openList("Coffee Spots")
        app.buttons.containing(.staticText, identifier: "Monmouth Coffee").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))

        let entryMap = app.buttons["Map of Monmouth Coffee"]
        XCTAssertTrue(entryMap.waitForExistence(timeout: 5))
        entryMap.tap()
        XCTAssertTrue(app.dialogButton("This List's Map").waitForExistence(timeout: 5), "the Entry's map doesn't offer the List's")
        CuratrUITour.screenshot("open-in-maps-sheet-list-map")
        app.dialogButton("This List's Map").tap()

        XCTAssertTrue(app.buttons["Show as List"].waitForExistence(timeout: 5), "didn't go back to the List as a map")
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monmouth Coffee'")).matching(NSPredicate(format: "label CONTAINS '9.0'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the map didn't open on the Entry's card")
        CuratrUITour.screenshot("list-map-focused-entry")
    }

    /// Opened through Recent Entries (#228), the Entry's screen gives way to its List as a map, and
    /// Back goes to Recent Entries rather than to the Entry left behind.
    func testAnEntryFromRecentEntriesShowsItOnTheListsMap() {
        app.buttons["Recent Entries"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Recent Entries").waitForExistence(timeout: 5))
        app.buttons.containing(.staticText, identifier: "Monmouth Coffee").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))

        let entryMap = app.buttons["Map of Monmouth Coffee"]
        XCTAssertTrue(entryMap.waitForExistence(timeout: 5))
        entryMap.tap()
        XCTAssertTrue(app.dialogButton("This List's Map").waitForExistence(timeout: 5), "the Entry's map doesn't offer the List's")
        app.dialogButton("This List's Map").tap()

        XCTAssertTrue(app.navBarTitle("Coffee Spots").waitForExistence(timeout: 5), "didn't open the Entry's List")
        XCTAssertTrue(app.buttons["Show as List"].exists, "the List didn't open as a map")
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monmouth Coffee'")).matching(NSPredicate(format: "label CONTAINS '9.0'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the map didn't open on the Entry's card")
        CuratrUITour.screenshot("list-map-from-recent-entry")

        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Recent Entries").waitForExistence(timeout: 5), "Back didn't go to Recent Entries")
    }

    /// Opened from the map, the map stays alive under the Entry and is focused while out of sight.
    func testAnEntryOpenedFromTheMapGoesBackToItsCard() {
        app.openList("Coffee Spots")
        app.buttons["Show as Map"].tap()
        let pin = app.buttons["Monmouth Coffee"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        pin.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monmouth Coffee'")).matching(NSPredicate(format: "label CONTAINS '9.0'")).firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))
        let entryMap = app.buttons["Map of Monmouth Coffee"]
        XCTAssertTrue(entryMap.waitForExistence(timeout: 5))
        entryMap.tap()
        app.dialogButton("This List's Map").tap()

        let monmouthCard = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monmouth Coffee'")).matching(NSPredicate(format: "label CONTAINS '9.0'")).firstMatch
        XCTAssertTrue(monmouthCard.waitForExistence(timeout: 5), "the map didn't come back on the Entry's card")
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
