import XCTest

/// Every sheet presents through `curatrSheet` (#154): cream, Curatr's bordered top edge, no glass
/// and no system grabber. Each still opens on its content and swipes away where it always could.
final class CuratrSheetTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testSheetsFromAList() {
        app.openList("Books I've Read")

        app.buttons["Sort and Filter"].tap()
        XCTAssertTrue(app.staticTexts["Sort & Filter"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("sort-filter-sheet")
        swipeSheetDown()
        XCTAssertTrue(app.staticTexts["Sort & Filter"].waitForNonExistence(timeout: 5), "Sort & Filter didn't swipe away")

        app.buttons["Add Entry"].tap()
        XCTAssertTrue(app.buttons["Record a Voice Entry"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("add-entry-sheet")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Record a Voice Entry"].waitForNonExistence(timeout: 5))
    }

    func testSheetsFromHome() {
        app.buttons["New List"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Basic Information"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("new-list-sheet")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Basic Information"].waitForNonExistence(timeout: 5))

        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Books I've Read").press(forDuration: 1)
        app.buttons["Share List"].tap()
        XCTAssertTrue(app.staticTexts["Share List"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("share-list-sheet")
        swipeSheetDown()
        XCTAssertTrue(app.staticTexts["Share List"].waitForNonExistence(timeout: 5), "Share List didn't swipe away")
    }

    func testReportAndPlaceSheets() {
        app.openList("Coffee Spots")
        app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Prufrock Coffee").waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        app.buttons["Report Entry"].tap()
        XCTAssertTrue(app.staticTexts["Report"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("report-sheet")
        swipeSheetDown()
        XCTAssertTrue(app.staticTexts["Report"].waitForNonExistence(timeout: 5), "Report didn't swipe away")

        app.buttons["Edit"].tap()
        app.buttons.matching(NSPredicate(format: "label == 'Prufrock Coffee'")).firstMatch.tap()
        CuratrUITour.allowLocationIfAsked()
        XCTAssertTrue(app.staticTexts["Choose a Place"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("place-picker-sheet")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Choose a Place"].waitForNonExistence(timeout: 5))
    }

    /// The sheet's own swipe-to-dismiss: a drag down from just under its top edge.
    private func swipeSheetDown() {
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        top.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
    }
}
