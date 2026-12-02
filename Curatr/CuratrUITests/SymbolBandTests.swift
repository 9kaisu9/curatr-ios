import XCTest

/// A List with a symbol icon opens on a band dotted in its ink (#275), so the band reads as
/// a picture against the page below, which takes the card colour too. Shown on a light card, a dark
/// one and the default colours.
final class SymbolBandTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testALightCardsBandIsDotted() {
        showBand(color: "#5FD9D0", screenshot: "symbol-band-teal")
    }

    func testADarkCardsBandIsDotted() {
        showBand(color: "#1B2A49", screenshot: "symbol-band-navy")
    }

    func testTheDefaultColoursBandIsDotted() {
        showBand(color: "default", screenshot: "symbol-band-default")
    }

    private func showBand(color: String, screenshot: String) {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeSymbolListColor", color])
        app.openList("Coffee Spots")
        XCTAssertTrue(app.staticTexts["Flat whites worth the detour."].waitForExistence(timeout: 5))
        CuratrUITour.screenshot(screenshot)
    }
}
