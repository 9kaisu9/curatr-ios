import XCTest

/// A List's symbol icon is drawn as a sticker (#274): the glyph in the font colour, a solid black
/// border hugging it and a black shadow down and to the right. Shown on the List's card at home and
/// in the icon picker, whose symbols are grouped by theme and found by plain words. The List's own
/// screen is shown by `SymbolBandTests`.
final class SymbolStickerTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheListCardShowsTheSymbolAsASticker() {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColors", "teal/black"])
        XCTAssertTrue(app.listCard("Coffee Spots").waitForExistence(timeout: 5))
        CuratrUITour.screenshot("symbol-sticker-card-teal-black")
    }

    func testThePickerGroupsItsSymbolsAndFindsThemByPlainWords() {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColors", "blue/white"])
        openIconPicker(in: app)
        XCTAssertTrue(app.staticTexts["Food and Drink"].exists, "the picker's symbols aren't grouped")
        // The List stores `cup.and.saucer.fill`; the picker offers it as `cup.and.saucer`, picked.
        let picked = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "Coffee")).firstMatch
        XCTAssertTrue(picked.exists, "the List's own symbol isn't shown as picked")
        CuratrUITour.screenshot("symbol-sticker-picker-blue-white")

        let search = app.textFields["Search icons..."]
        search.tap()
        search.typeText("dinner")
        XCTAssertTrue(app.buttons["Restaurant"].waitForExistence(timeout: 5), "\"dinner\" didn't find the fork and knife")
        XCTAssertFalse(app.staticTexts["Food and Drink"].exists, "a search shows its matches without the headings")
        CuratrUITour.screenshot("symbol-sticker-picker-search")
    }

    private func openIconPicker(in app: XCUIApplication) {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Coffee Spots").press(forDuration: 1)
        XCTAssertTrue(app.buttons["Edit List"].waitForExistence(timeout: 5))
        app.buttons["Edit List"].tap()
        let image = app.buttons["Coffee"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()
        XCTAssertTrue(app.dialogButton("Choose Icon").waitForExistence(timeout: 5))
        app.dialogButton("Choose Icon").tap()
        XCTAssertTrue(app.staticTexts["Choose Icon"].waitForExistence(timeout: 5))
    }
}
