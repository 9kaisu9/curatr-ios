import XCTest

/// The Appearance on the Account's own Profile: Light, Dark or Follow System, in force at once and
/// after a relaunch, with Follow System following the phone while Curatr is open (#289).
final class AppearanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // That run holds every launch to one Appearance, so choosing another here couldn't stick.
        try XCTSkipIf(CuratrUITour.appearance != nil)
        XCUIDevice.shared.appearance = .light
    }

    override func tearDown() {
        XCUIDevice.shared.appearance = .light
        super.tearDown()
    }

    /// Each choice shows straight away, on the screen it was made on.
    func testAChoiceTakesEffectAtOnce() {
        let app = CuratrUITour.launchSignedIn()
        openAppearanceOnFollowSystem(in: app)
        XCTAssertFalse(screenIsDark)

        app.buttons["Dark"].tap()
        XCTAssertTrue(app.buttons["Dark"].isSelected)
        XCTAssertTrue(screenIsDark)
        CuratrUITour.screenshot("appearance-dark-profile")

        app.buttons["Light"].tap()
        XCTAssertFalse(screenIsDark)
        CuratrUITour.screenshot("appearance-light-profile")

        // The phone is light, so letting go of Dark lands on light.
        app.buttons["Dark"].tap()
        XCTAssertTrue(screenIsDark)
        app.buttons["Follow System"].tap()
        XCTAssertFalse(screenIsDark)
    }

    /// With Follow System, the phone changing changes Curatr while it's open. With a choice of its
    /// own, it doesn't.
    func testFollowSystemFollowsThePhoneWhileOpen() {
        let app = CuratrUITour.launchSignedIn()
        openAppearanceOnFollowSystem(in: app)
        XCTAssertTrue(app.buttons["Follow System"].isSelected)

        XCUIDevice.shared.appearance = .dark
        XCTAssertTrue(screenIsDark)
        XCUIDevice.shared.appearance = .light
        XCTAssertFalse(screenIsDark)

        app.buttons["Dark"].tap()
        XCUIDevice.shared.appearance = .light
        XCTAssertTrue(screenIsDark)

        XCUIDevice.shared.appearance = .dark
        app.buttons["Light"].tap()
        XCTAssertFalse(screenIsDark)

        app.buttons["Follow System"].tap()
        XCTAssertTrue(screenIsDark)
    }

    /// The choice is still there, and still in force, after a relaunch.
    func testAChoiceSurvivesARelaunch() {
        let app = CuratrUITour.launchSignedIn()
        openAppearanceOnFollowSystem(in: app)
        app.buttons["Dark"].tap()

        // Let the choice reach the disk before the app goes.
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 15))
        XCTAssertTrue(screenIsDark)
        CuratrUITour.screenshot("appearance-dark-home")
        openAppearance(in: app)
        XCTAssertTrue(app.buttons["Dark"].isSelected)
        app.buttons["Follow System"].tap()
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

    /// Every test starts from Follow System, whatever the last one left chosen.
    private func openAppearanceOnFollowSystem(in app: XCUIApplication) {
        openAppearance(in: app)
        app.buttons["Follow System"].tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// Reads the screen itself: the left margin, halfway down, is the page on Your Profile and home.
    /// A control's selected state says what was chosen, not what's drawn.
    private var screenIsDark: Bool {
        Thread.sleep(forTimeInterval: 1)
        let image = XCUIScreen.main.screenshot().image
        guard let cgImage = image.cgImage,
              let context = CGContext(
                  data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else {
            XCTFail("no screenshot")
            return false
        }
        let x = CGFloat(cgImage.width) * 0.02
        let y = CGFloat(cgImage.height) / 2
        context.draw(cgImage, in: CGRect(x: -x, y: -y, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
        guard let red = context.data?.load(as: UInt8.self) else {
            XCTFail("no pixel")
            return false
        }
        return red < 128
    }
}
