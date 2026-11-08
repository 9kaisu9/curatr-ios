import XCTest

/// The theme picker (#251), through the app as someone uses it. What's drawn is read from the
/// screen itself: the left margin, halfway down, is the ground on every screen here. A control's
/// selected state only says what was chosen.
final class ThemeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // That run holds every launch to one theme, so choosing another here couldn't stick.
        try XCTSkipIf(CuratrUITour.theme != nil)
        XCUIDevice.shared.appearance = .light
    }

    override func tearDown() {
        XCUIDevice.shared.appearance = .light
        super.tearDown()
    }

    /// Each free choice shows straight away, on the screen it was made on.
    func testAFreeChoiceTakesEffectAtOnce() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)
        XCTAssertEqual(ground, .light)

        app.buttons["theme-dark"].tap()
        XCTAssertTrue(app.buttons["theme-dark"].isSelected)
        XCTAssertEqual(ground, .dark)

        app.buttons["theme-light"].tap()
        XCTAssertEqual(ground, .light)

        // The phone is light, so letting go of Dark must land on light.
        app.buttons["theme-dark"].tap()
        app.buttons["theme-system"].tap()
        XCTAssertEqual(ground, .light)
    }

    /// With Follow System, the phone changing changes Curatr while it's open. With a choice of its
    /// own, it doesn't.
    func testFollowSystemFollowsThePhoneWhileOpen() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)

        XCUIDevice.shared.appearance = .dark
        XCTAssertEqual(ground, .dark)
        XCUIDevice.shared.appearance = .light
        XCTAssertEqual(ground, .light)

        app.buttons["theme-dark"].tap()
        XCTAssertEqual(ground, .dark)
        app.buttons["theme-system"].tap()
    }

    /// A free choice is still there, and still in force, after a relaunch.
    func testAFreeChoiceSurvivesARelaunch() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)
        app.buttons["theme-dark"].tap()
        relaunch(app)
        XCTAssertEqual(ground, .dark)
        openPicker(in: app)
        XCTAssertTrue(app.buttons["theme-dark"].isSelected)
        app.buttons["theme-system"].tap()
    }

    /// Without Curatr Pro, a paid theme is a preview of the whole app, undone by leaving the picker.
    func testWithoutCuratrProAPaidThemeIsAPreview() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)
        app.buttons["theme-brutalist"].tap()
        XCTAssertEqual(ground, .brutalist)
        XCTAssertTrue(app.buttons["Keep Brutalist"].exists)
        CuratrUITour.screenshot("theme-picker-preview")

        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["theme-row"].waitForExistence(timeout: 5))
        XCTAssertEqual(ground, .light)

        // A dark theme's preview gives the phone's light back too, not only its colours.
        app.buttons["theme-row"].tap()
        app.buttons["theme-flat"].tap()
        XCTAssertEqual(ground, .flat)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["theme-row"].waitForExistence(timeout: 5))
        XCTAssertEqual(ground, .light)
    }

    /// Quitting while previewing goes back to what was there.
    func testAPreviewDoesntSurviveARelaunch() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)
        app.buttons["theme-flat"].tap()
        XCTAssertEqual(ground, .flat)
        relaunch(app)
        XCTAssertEqual(ground, .light)
    }

    /// Keep opens the paywall with the theme's own reason.
    func testKeepOpensThePaywallWithTheThemesReason() {
        let app = CuratrUITour.launchSignedIn()
        openPickerOnFollowSystem(in: app)
        app.buttons["theme-smooth"].tap()
        app.buttons["Keep Smooth"].tap()
        let reason = app.staticTexts["paywall-reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        XCTAssertEqual(reason.label, "Smooth comes with Curatr Pro")
        // A sheet is presented apart from the screen under it, and still draws in the theme.
        XCTAssertEqual(ground, .smooth)
        CuratrUITour.screenshot("theme-paywall")
    }

    /// With Curatr Pro there's no Keep step: a tap applies and keeps the choice, past a relaunch.
    func testWithCuratrProAPaidThemeIsKept() {
        let app = CuratrUITour.launchSignedIn(arguments: ["-fakeCuratrPro", "YES"])
        openPickerOnFollowSystem(in: app)
        app.buttons["theme-flat"].tap()
        XCTAssertEqual(ground, .flat)
        XCTAssertFalse(app.buttons["Keep Flat"].exists)

        relaunch(app)
        XCTAssertEqual(ground, .flat)
        openPicker(in: app)
        app.buttons["theme-system"].tap()
    }

    // MARK: - Helpers

    private func relaunch(_ app: XCUIApplication) {
        // Let the choice reach the disk before the app goes.
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 15))
    }

    private func openPicker(in app: XCUIApplication) {
        app.homeScreen.tap()
        let row = app.buttons["theme-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        for _ in 0..<5 where !row.isHittable {
            app.swipeUp()
        }
        row.tap()
        XCTAssertTrue(app.navBarTitle("Theme").waitForExistence(timeout: 5))
    }

    /// Every test starts from Follow System, whatever the last one left chosen.
    private func openPickerOnFollowSystem(in app: XCUIApplication) {
        openPicker(in: app)
        app.buttons["theme-system"].tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// Which theme's background the screen's ground is.
    private enum Ground: Equatable {
        case light, dark, brutalist, flat, smooth, other(UInt8, UInt8, UInt8)

        init(red: UInt8, green: UInt8, blue: UInt8) {
            func near(_ hex: UInt32) -> Bool {
                abs(Int(red) - Int(hex >> 16 & 0xFF)) < 4
                    && abs(Int(green) - Int(hex >> 8 & 0xFF)) < 4
                    && abs(Int(blue) - Int(hex & 0xFF)) < 4
            }
            if near(0xF5F3ED) { self = .light }
            else if near(0x1B1814) { self = .dark }
            else if near(0xFFE14D) { self = .brutalist }
            else if near(0x10141C) { self = .flat }
            else if near(0xF6F1F8) { self = .smooth }
            else { self = .other(red, green, blue) }
        }
    }

    private var ground: Ground {
        Thread.sleep(forTimeInterval: 1)
        let image = XCUIScreen.main.screenshot().image
        guard let cgImage = image.cgImage,
              let context = CGContext(
                  data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else {
            XCTFail("no screenshot")
            return .other(0, 0, 0)
        }
        let x = CGFloat(cgImage.width) * 0.02
        let y = CGFloat(cgImage.height) / 2
        context.draw(cgImage, in: CGRect(x: -x, y: -y, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self) else {
            XCTFail("no pixel")
            return .other(0, 0, 0)
        }
        return Ground(red: pixel[0], green: pixel[1], blue: pixel[2])
    }
}
