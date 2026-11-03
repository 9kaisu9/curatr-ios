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
        CuratrUITour.screenshot("home")
        app.buttons["Lists"].firstMatch.tap()
        assertPushed(title: "Lists", screenshot: "list-browser")
        app.buttons.containing(.staticText, identifier: "Books I've Read").firstMatch.tap()
        assertPushed(title: "Books I've Read", screenshot: "list-entries")

        swipeBack()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5), "edge-swipe left List entries")
        tapBack()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "back left the List browser")

        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5))
        swipeBack()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "edge-swipe left the List browser")
    }

    func testEntryDetailAndEditing() {
        openList("Books I've Read")
        app.buttons.containing(.staticText, identifier: "The Remains of the Day").firstMatch.tap()
        assertPushed(title: "The Remains of the Day", screenshot: "entry-detail")

        app.editEntry()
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
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "edge-swipe left Recent Entries")
        app.buttons["Recent Entries"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Recent Entries").waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "back left Recent Entries")
    }

    /// The Entry's Name shows large in its content, so the bar leaves it out until it scrolls away.
    /// The Entry's buttons float: its content scrolls up beneath them to the top of the screen. A
    /// long Note at the largest text size, so the Entry is long enough to scroll.
    func testEntryScrollsUnderFloatingButtons() {
        app.terminate()
        app = CuratrUITour.launchSignedIn(largestText: true)
        openList("Books I've Read")
        app.buttons.containing(.staticText, identifier: "The Remains of the Day").firstMatch.tap()
        XCTAssertTrue(navBarTitle("The Remains of the Day").waitForExistence(timeout: 5))
        app.editEntry()
        let notes = app.textFields.element(boundBy: app.textFields.count - 1)
        notes.tap()
        notes.typeText(String(repeating: "A butler looks back on a life of service. ", count: 12))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["More"].waitForExistence(timeout: 5))

        app.swipeUp()
        XCTAssertTrue(app.buttons["Back"].isHittable, "the floating buttons scrolled away")
        CuratrUITour.screenshot("entry-detail-scrolled")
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

    /// Owning no Public List, the Account's Profile is private, so there's no page to view (#193).
    func testAPrivateOwnProfileHasNoPageToView() {
        app.buttons["Your Profile"].tap()
        assertPushed(title: "Your Profile", screenshot: "own-profile")
        XCTAssertFalse(app.buttons["View My Profile"].exists, "a private Profile offered its page")
        app.swipeUp()
        XCTAssertTrue(app.buttons["Sign Out"].waitForExistence(timeout: 5), "Your Profile has no Sign Out")
        CuratrUITour.screenshot("own-profile-account")
        swipeBack()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "edge-swipe left Your Profile")
    }

    func testAPublicOwnProfileOpensItsPage() {
        app = CuratrUITour.launchSignedIn(as: "Other")
        app.buttons["Your Profile"].tap()
        assertPushed(title: "Your Profile", screenshot: "own-profile-public")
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
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 5), "edge-swipe left Your Profile")
        app.signOut()
    }

    // MARK: Helpers

    private func assertPushed(title: String, screenshot name: String) {
        XCTAssertTrue(navBarTitle(title).waitForExistence(timeout: 5), "\(title) didn't open")
        XCTAssertTrue(app.buttons["Back"].exists, "\(title) has no back button")
        XCTAssertFalse(app.navigationBars.firstMatch.isHittable, "\(title) shows the system navigation bar")
        CuratrUITour.screenshot(name)
    }

    private func navBarTitle(_ title: String) -> XCUIElement { app.navBarTitle(title) }
    private func openList(_ name: String) { app.openList(name) }
    private func tapBack() { app.buttons["Back"].firstMatch.tap() }
    private func swipeBack() { app.swipeBack() }
}
