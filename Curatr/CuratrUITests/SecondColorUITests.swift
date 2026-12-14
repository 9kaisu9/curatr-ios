import XCTest

/// A List's second colour (#286): picked in Edit List, it colours the List's icon and its Entries'
/// name cells and chips.
final class SecondColorUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func testPickingASecondColourColoursTheListAndItsEntries() {
        app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColor", "#FF7A70", "-fakeCoffeeSpotsFields", "every"])
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Coffee Spots").press(forDuration: 1)
        XCTAssertTrue(app.buttons["Edit List"].waitForExistence(timeout: 5))
        app.buttons["Edit List"].tap()

        let field = app.buttons["Color, card Red, second Automatic"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertTrue(app.buttons["Second Teal"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Second Automatic"].isSelected)
        XCTAssertFalse(app.buttons["Second Red"].exists, "the card's own colour is offered as the second")
        app.buttons["Second Teal"].tap()
        XCTAssertTrue(app.buttons["Second Teal"].isSelected)
        CuratrUITour.screenshot("second-color-picker")

        // Picking the card as the second colour puts the second back to Automatic.
        app.buttons["Card Teal"].tap()
        XCTAssertTrue(app.buttons["Second Automatic"].isSelected, "the card's own colour stayed the second")
        app.buttons["Card Red"].tap()
        app.buttons["Second Teal"].tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Color, card Red, second Teal"].waitForExistence(timeout: 5))

        app.tapOnScreen("Next")
        app.tapOnScreen("Next")
        app.tapOnScreen("Save")
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 10), "saving didn't come back")

        app.listCard("Coffee Spots").tap()
        XCTAssertTrue(app.navBarTitle("Coffee Spots").waitForExistence(timeout: 5))
        CuratrUITour.screenshot("second-color-list")
    }

    /// The issue's four pairs, on a List's screen and an Entry.
    func testScreenshots() {
        for (card, second, name) in [
            ("default", "#000000", "white-black"), ("#000000", "#FFDC58", "black-yellow"),
            ("#FF7A70", "#5FD9D0", "red-teal"), ("#5FD9D0", "#FFFFFF", "teal-white"),
        ] {
            app = CuratrUITour.launchSignedIn(arguments: [
                "-fakeSymbolListColor", card, "-fakeSecondListColor", second, "-fakeCoffeeSpotsFields", "every",
            ])
            app.openList("Coffee Spots")
            CuratrUITour.screenshot("second-color-\(name)-list")
            let search = app.textFields["Search by Name or Place"]
            search.tap()
            search.typeText("Kaffeine\n")
            app.buttons.containing(.staticText, identifier: "Kaffeine").firstMatch.tap()
            XCTAssertTrue(app.navBarTitle("Kaffeine").waitForExistence(timeout: 5))
            app.swipeUp()
            CuratrUITour.screenshot("second-color-\(name)-entry")
            app.terminate()
        }
    }
}
