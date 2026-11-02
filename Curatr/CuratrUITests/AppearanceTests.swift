import XCTest

final class AppearanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // That run holds every launch to one Appearance, so choosing another here couldn't stick.
        try XCTSkipIf(CuratrUITour.appearance != nil)
    }

    /// The choice shows at once on the Account's own Profile, and is still there after a relaunch.
    func testAChosenAppearanceSurvivesARelaunch() {
        let app = CuratrUITour.launchSignedIn()
        openAppearance(in: app)
        XCTAssertTrue(app.buttons["Follow System"].isSelected)

        app.buttons["Dark"].tap()
        XCTAssertTrue(app.buttons["Dark"].isSelected)
        XCTAssertFalse(app.buttons["Follow System"].isSelected)
        CuratrUITour.screenshot("appearance-dark")

        // Let the choice reach the disk before the app goes.
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 15))
        CuratrUITour.screenshot("appearance-dark-home")
        openAppearance(in: app)
        XCTAssertTrue(app.buttons["Dark"].isSelected)

        // Back as it was, for whichever test runs next.
        app.buttons["Follow System"].tap()
        XCTAssertTrue(app.buttons["Follow System"].isSelected)
        Thread.sleep(forTimeInterval: 2)
    }

    private func openAppearance(in app: XCUIApplication) {
        app.homeScreen.tap()
        let dark = app.buttons["Dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        for _ in 0..<4 where !dark.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(dark.isHittable)
    }
}
