import XCTest

/// A List's colours all follow from its card colour (#283), on its card at home, its own screen and
/// an Entry's: shown for every preset, the default, a stored dark hex, a stored light hex and an old
/// preset's name. The picker offers the presets alone.
final class ListPaletteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEveryColourOnHomeAListAndAnEntry() {
        let colors = [
            ("default", "default"), ("black", "#000000"), ("red", "#FF7A70"), ("orange", "#FFA64D"), ("yellow", "#FFDC58"),
            ("green", "#7EDC8B"), ("teal", "#5FD9D0"), ("blue", "#74B9FF"), ("purple", "#B79CFF"), ("pink", "#FF90E8"),
            ("dark-hex", "#1B2A49"), ("light-hex", "#DFF5E1"), ("old-yellow", "yellow"),
        ]
        for (name, stored) in colors {
            show(stored, as: name)
        }
    }

    func testAColourAtTheLargestText() {
        show("#74B9FF", as: "largest-text", largestText: true)
    }

    func testThePickerOffersThePresetsAndMarksTheOneAnOldPresetDrawsAs() {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColor", "yellow"])
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Coffee Spots").press(forDuration: 1)
        XCTAssertTrue(app.buttons["Edit List"].waitForExistence(timeout: 5))
        app.buttons["Edit List"].tap()
        let field = app.buttons["Color, card Green, second Automatic"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the old lime \"yellow\" isn't called Green")
        XCTAssertFalse(app.staticTexts["Font Color"].exists)
        field.tap()
        XCTAssertTrue(app.buttons["Card Purple"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Card Green"].isSelected)
        XCTAssertFalse(app.staticTexts["Hex"].exists)
        CuratrUITour.screenshot("list-palette-picker")
        app.buttons["Card Purple"].tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Color, card Purple, second Automatic"].waitForExistence(timeout: 5))
    }

    private func show(_ stored: String, as name: String, largestText: Bool = false) {
        let app = CuratrUITour.launchSignedIn(largestText: largestText, arguments: ["-fakeSymbolListColor", stored])
        CuratrUITour.screenshot("list-palette-\(name)-home")
        app.openList("Coffee Spots")
        CuratrUITour.screenshot("list-palette-\(name)-list")
        let row = app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navBarTitle("Prufrock Coffee").waitForExistence(timeout: 5))
        CuratrUITour.screenshot("list-palette-\(name)-entry")
        app.terminate()
    }
}
