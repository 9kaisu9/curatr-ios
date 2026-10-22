import XCTest

/// Every pushed screen draws `CuratrNavBar` instead of the system bar (#151, ADR-0012). These walk
/// the Debug build's fake Lists to each of them, check its back button and edge-swipe both pop it,
/// and leave a screenshot of each for review (`CuratrUITour`).
final class CuratrNavBarTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testListBrowserAndListEntries() {
        app.buttons["Lists"].firstMatch.tap()
        assertPushed(title: "Lists", screenshot: "list-browser")
        app.buttons.containing(.staticText, identifier: "Books I've Read").firstMatch.tap()
        assertPushed(title: "Books I've Read", screenshot: "list-entries")

        swipeBack()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5), "edge-swipe left List entries")
        tapBack()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5), "back left the List browser")

        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5))
        swipeBack()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5), "edge-swipe left the List browser")
    }

    func testEntryDetailAndEditing() {
        openList("Books I've Read")
        app.buttons.containing(.staticText, identifier: "The Remains of the Day").firstMatch.tap()
        assertPushed(title: "The Remains of the Day", screenshot: "entry-detail")

        app.buttons["Edit"].tap()
        XCTAssertTrue(navBarTitle("Edit Entry").waitForExistence(timeout: 5))
        CuratrUITour.screenshot("entry-detail-editing")
        // Mid-edit an edge-swipe mustn't drop the edit; only Cancel leaves it.
        swipeBack()
        XCTAssertTrue(navBarTitle("Edit Entry").exists, "edge-swipe left an open edit")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(navBarTitle("The Remains of the Day").waitForExistence(timeout: 5))

        swipeBack()
        XCTAssertTrue(navBarTitle("Books I've Read").waitForExistence(timeout: 5), "edge-swipe left the Entry")
        app.buttons.containing(.staticText, identifier: "The Remains of the Day").firstMatch.tap()
        XCTAssertTrue(navBarTitle("The Remains of the Day").waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(navBarTitle("Books I've Read").waitForExistence(timeout: 5), "back left the Entry")
    }

    func testEntryWithAPlaceAndPinDrop() {
        openList("Coffee Spots")
        app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch.tap()
        assertPushed(title: "Prufrock Coffee", screenshot: "entry-detail-place")
        tapBack()

        app.buttons["Add Entry"].tap()
        app.buttons["Choose a Place"].firstMatch.tap()
        CuratrUITour.allowLocationIfAsked()
        let pickOnMap = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pick it on the map'")).firstMatch
        XCTAssertTrue(pickOnMap.waitForExistence(timeout: 5))
        pickOnMap.tap()
        assertPushed(title: "Pick on map", screenshot: "pin-drop")
        swipeBack()
        XCTAssertTrue(pickOnMap.waitForExistence(timeout: 5), "edge-swipe left Pick on map")
        pickOnMap.tap()
        XCTAssertTrue(navBarTitle("Pick on map").waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(pickOnMap.waitForExistence(timeout: 5), "back left Pick on map")
    }

    func testRecentEntries() {
        app.buttons["Recent Entries"].firstMatch.tap()
        assertPushed(title: "Recent Entries", screenshot: "recent-entries")
        swipeBack()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5), "edge-swipe left Recent Entries")
        app.buttons["Recent Entries"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Recent Entries").waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5), "back left Recent Entries")
    }

    /// A recent Entry loads its List's Schema before Entry detail can show, which once flashed the
    /// system bar's back button — so it's checked the moment the row is tapped, not only once open.
    func testRecentEntryOpensEntryDetail() {
        app.buttons["Recent Entries"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Recent Entries").waitForExistence(timeout: 5))
        app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch.tap()
        XCTAssertFalse(app.navigationBars.firstMatch.isHittable, "a recent Entry showed the system bar while opening")
        assertPushed(title: "Prufrock Coffee", screenshot: "recent-entry-detail")

        swipeBack()
        XCTAssertTrue(navBarTitle("Recent Entries").waitForExistence(timeout: 5), "edge-swipe left a recent Entry")
    }

    func testOwnProfileAndProfile() {
        app.buttons["Your Profile"].tap()
        assertPushed(title: "Your Profile", screenshot: "own-profile")
        app.buttons["View My Profile"].tap()
        let profileTitle = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '@'")).firstMatch
        XCTAssertTrue(profileTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back"].exists)
        CuratrUITour.screenshot("profile")

        swipeBack()
        XCTAssertTrue(navBarTitle("Your Profile").waitForExistence(timeout: 5), "edge-swipe left the Profile")
        app.buttons["View My Profile"].tap()
        XCTAssertTrue(profileTitle.waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(navBarTitle("Your Profile").waitForExistence(timeout: 5), "back left the Profile")
        swipeBack()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5), "edge-swipe left Your Profile")
    }

    // MARK: Helpers

    /// Through the List browser, since home's Recent Entries name their Lists too.
    private func openList(_ name: String) {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5))
        app.buttons.containing(.staticText, identifier: name).firstMatch.tap()
        XCTAssertTrue(navBarTitle(name).waitForExistence(timeout: 5))
    }

    /// The nav bar's title, marked as a header so it can't be mistaken for the same words in the
    /// screen's body.
    private func navBarTitle(_ title: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", title))
            .matching(NSPredicate(format: "(traits & %d) != 0", UIAccessibilityTraits.header.rawValue))
            .firstMatch
    }

    private func assertPushed(title: String, screenshot name: String) {
        XCTAssertTrue(navBarTitle(title).waitForExistence(timeout: 5), "\(title) didn't open")
        XCTAssertTrue(app.buttons["Back"].exists, "\(title) has no back button")
        XCTAssertFalse(app.navigationBars.firstMatch.isHittable, "\(title) shows the system navigation bar")
        CuratrUITour.screenshot(name)
    }

    private func tapBack() {
        app.buttons["Back"].firstMatch.tap()
    }

    /// The interactive pop: a drag in from the screen's left edge.
    private func swipeBack() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
    }
}
