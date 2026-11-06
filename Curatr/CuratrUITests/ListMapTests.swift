import XCTest

/// One List's Entries on a map (#157): the List / Map toggle on a List that uses Places, its pins and
/// Entry card (#265), and the count of Entries without a Place.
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
        let card = card("Monmouth Coffee")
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
        let card = card("Monmouth Coffee")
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
        let card = card("Monmouth Coffee")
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
        card("Monmouth Coffee").tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))
        let entryMap = app.buttons["Map of Monmouth Coffee"]
        XCTAssertTrue(entryMap.waitForExistence(timeout: 5))
        entryMap.tap()
        app.dialogButton("This List's Map").tap()

        let monmouthCard = card("Monmouth Coffee")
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

    /// The card (#265): big with the Entry's Main Photo, small without one, with the Place's address
    /// and the Rating beside a Favorite toggle that marks the pin too. Tapping the map puts it away.
    func testTheCardShowsTheAddressAndTogglesTheFavorite() {
        app.openList("Coffee Spots")
        app.buttons["Show as Map"].tap()

        let monmouthPin = app.buttons["Monmouth Coffee"].firstMatch
        XCTAssertTrue(monmouthPin.waitForExistence(timeout: 5))
        monmouthPin.tap()
        let small = card("Monmouth Coffee")
        XCTAssertTrue(small.waitForExistence(timeout: 5), "tapping a pin didn't show its Entry's card")
        XCTAssertTrue(small.label.contains("2 Park St, London"), "the card doesn't show the Place's address")
        let toggle = app.switches["FavoriteToggle"]
        XCTAssertEqual(toggle.value as? String, "0")
        CuratrUITour.screenshot("list-map-card-small")

        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1", "the tap didn't mark it at once")
        XCTAssertTrue(app.buttons["Monmouth Coffee, Favorite"].firstMatch.waitForExistence(timeout: 5), "the pin didn't follow the mark")
        XCTAssertTrue(app.buttons["Show as List"].exists, "the tap left the map")
        let smallHeight = cardFrame().height

        let kaffeinePin = app.buttons["Kaffeine"].firstMatch
        kaffeinePin.tap()
        XCTAssertTrue(card("Kaffeine").waitForExistence(timeout: 5))
        XCTAssertGreaterThan(cardFrame().height, smallHeight + 100, "an Entry with a Main Photo didn't get the big card")
        CuratrUITour.screenshot("list-map-card-photo")

        // Tapping the map beside every pin puts the card away.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.25)).tap()
        XCTAssertTrue(card("Kaffeine").waitForNonExistence(timeout: 5), "tapping the map didn't close the card")

        // The mark was saved, not just shown: the List has it.
        app.buttons["Show as List"].tap()
        XCTAssertTrue(
            app.buttons.containing(.staticText, identifier: "Monmouth Coffee").firstMatch.images["FavoriteBadge"].waitForExistence(timeout: 5),
            "the map's mark isn't in the List"
        )
    }

    /// The open card's Name and address, which open its Entry.
    private func card(_ name: String) -> XCUIElement {
        app.buttons.matching(identifier: "EntryMapCard").matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// The whole card, photo and all: from the top of whatever sits over the Name to the card's foot.
    private func cardFrame() -> CGRect {
        app.otherElements.matching(identifier: "EntryMapCardContainer").firstMatch.frame
    }
}
