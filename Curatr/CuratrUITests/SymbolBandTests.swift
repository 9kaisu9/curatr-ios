import XCTest

/// A List with a symbol icon opens on a band dotted in its font colour (#275), so the band reads as
/// a picture against the page below, which takes the card colour too. Shown on a light card, a dark
/// one and the default colours.
final class SymbolBandTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testALightCardsBandIsDotted() {
        showBand(colors: "teal/black", screenshot: "symbol-band-teal-black")
    }

    func testADarkCardsBandIsDotted() {
        showBand(colors: "blue/white", screenshot: "symbol-band-blue-white")
    }

    func testTheDefaultColoursBandIsDotted() {
        showBand(colors: "default/default", screenshot: "symbol-band-default")
    }

    private func showBand(colors: String, screenshot: String) {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColors", colors])
        app.openList("Coffee Spots")
        XCTAssertTrue(app.staticTexts["Flat whites worth the detour."].waitForExistence(timeout: 5))
        CuratrUITour.screenshot(screenshot)
    }
}
