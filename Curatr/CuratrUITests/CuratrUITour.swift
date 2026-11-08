import XCTest

/// Shared driving for the UI tests: launching the Debug build signed in, and saving screenshots for
/// a PR's before/after review.
///
/// The Debug build's data is the fakes, but signing in is a real password grant against the local
/// `supabase start` stack (`DebugTestAccount`), so that has to be running.
///
/// Screenshots are attached to the test result, and also written as PNGs to `SCREENSHOT_DIR` when
/// it's set — pass it as `TEST_RUNNER_SCREENSHOT_DIR=<dir> xcodebuild test …`. Add
/// `TEST_RUNNER_APPEARANCE=dark` to run the whole tour in dark, `TEST_RUNNER_THEME=<id>` to run it in
/// any registered theme by its ID (`brutalist`, `flat`, `smooth`, …), and `TEST_RUNNER_STRESS_THEME=1`
/// to run it in the stress theme.
enum CuratrUITour {
    /// The Appearance every launch is held to for this run, if any.
    static var appearance: String? {
        ProcessInfo.processInfo.environment["APPEARANCE"].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The theme every launch is drawn in for this run, by its ID, if any: a paid one draws without
    /// Curatr Pro, so the tour sees every screen in it (#251).
    static var theme: String? {
        ProcessInfo.processInfo.environment["THEME"].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Whether this run draws the app in `CuratrDrawing.stress` (square corners, a thick border, a
    /// hard shadow), to see every control follow the theme (#262).
    static var isStressTheme: Bool {
        ProcessInfo.processInfo.environment["STRESS_THEME"] == "1"
    }

    /// `largestText` launches at the largest accessibility text size, for what Dynamic Type does
    /// to a screen.
    ///
    /// A session outlives the app, so whichever Account was last signed in comes back on launch.
    /// Every test but first run's is Owner's; one asking for another Account signs out first, and
    /// signs back out when done (`signOut()`), so the next Owner test signs in afresh.
    ///
    /// `arguments` are extra launch arguments, such as `-fakeListLimit 2`.
    static func launchSignedIn(as account: String = "Owner", largestText: Bool = false, arguments: [String] = []) -> XCUIApplication {
        // The picker is a system menu, which at the largest text pushes later Accounts off screen
        // where they can't be reached: sign in at the default size, then come back at the largest.
        if largestText, account != "Owner" {
            let signedIn = launchSignedIn(as: account)
            // Let the session reach the keychain before the app goes.
            Thread.sleep(forTimeInterval: 2)
            signedIn.terminate()
        }
        let app = XCUIApplication()
        app.launchArguments += arguments
        if let appearance {
            app.launchArguments += ["-appearance", appearance]
        }
        if let theme {
            app.launchArguments += ["-curatrTourTheme", theme]
        }
        if isStressTheme {
            app.launchArguments += ["-curatrStressTheme", "YES"]
        }
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let signIn = app.buttons["Sign in as a test Account (DEBUG)"]
        if account != "Owner", !largestText, !signIn.waitForExistence(timeout: 3), app.homeScreen.exists {
            app.signOut()
        }
        if signIn.waitForExistence(timeout: 3) {
            let pick = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", account)).firstMatch
            signIn.tap()
            // Just after signing out the screen can still be settling, and the menu misses the tap.
            if !pick.waitForExistence(timeout: 3) { signIn.tap() }
            pick.tap()
        }
        XCTAssertTrue(app.homeScreen.waitForExistence(timeout: 15), "never reached home")
        return app
    }

    /// The system's location prompt, over the app. It's drawn by iOS in the Simulator's own language,
    /// which the scheme's language doesn't reach, so its buttons go by position, as `LocationAnswer` lists them.
    static var locationPrompt: XCUIElement {
        XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
    }

    enum LocationAnswer: Int {
        case allowOnce
        case allowWhileUsing
        case dontAllow
    }

    static func answerLocationPrompt(_ answer: LocationAnswer) {
        locationPrompt.buttons.element(boundBy: answer.rawValue).tap()
    }

    /// The Place picker asks for location on its first open; the system's prompt sits over it.
    static func allowLocationIfAsked() {
        if locationPrompt.waitForExistence(timeout: 3) { answerLocationPrompt(.allowWhileUsing) }
    }

    static func screenshot(_ name: String) {
        // Let a push or sheet finish animating first.
        Thread.sleep(forTimeInterval: 1)
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: "Screenshot \(name)") { $0.add(attachment) }
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: url)
        }
    }
}

extension XCUIApplication {
    /// A `CuratrNavBar` title, marked as a header so it can't be mistaken for the same words in the
    /// screen's body.
    /// Home has no title, so it's known by its profile button, which no other screen has.
    var homeScreen: XCUIElement { buttons["Your Profile"] }

    /// Signs out from home, through the Account's own Profile.
    func signOut() {
        homeScreen.tap()
        let signOut = buttons["Sign Out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        // At the foot of the Profile, below whatever else it shows.
        for _ in 0..<5 where !signOut.isHittable { swipeUp() }
        signOut.tap()
        XCTAssertTrue(buttons["Sign in as a test Account (DEBUG)"].waitForExistence(timeout: 10), "never signed out")
    }

    /// Opens edit mode on the Entry screen, from its "⋯" menu.
    func editEntry() {
        buttons["More"].tap()
        buttons["Edit Entry"].tap()
    }

    func navBarTitle(_ title: String) -> XCUIElement {
        staticTexts.matching(NSPredicate(format: "label == %@", title))
            .matching(NSPredicate(format: "(traits & %d) != 0", UIAccessibilityTraits.header.rawValue))
            .firstMatch
    }

    /// Opens a List's Entries through the List browser, since home's Recent Entries name their
    /// Lists too.
    func openList(_ name: String) {
        buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(navBarTitle("Lists").waitForExistence(timeout: 5))
        listCard(name).tap()
        XCTAssertTrue(navBarTitle(name).waitForExistence(timeout: 5))
    }

    func listCard(_ name: String) -> XCUIElement {
        buttons.containing(.staticText, identifier: name).firstMatch
    }

    /// The interactive pop: a drag in from the screen's left edge.
    func swipeBack() {
        let edge = coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
    }

    /// A tap well away from anything, to close whatever's open over the screen — low down, clear
    /// of a menu opened from the top, or `atTop`, clear of an action sheet at the bottom.
    func tapOutside(atTop: Bool = false) {
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: atTop ? 0.15 : 0.92)).tap()
    }

    /// A button in an open `CuratrDialog` or `CuratrActionSheet`, rather than the page's own of the
    /// same name behind it.
    func dialogButton(_ title: String) -> XCUIElement {
        buttons.matching(identifier: "CuratrDialogAction").matching(NSPredicate(format: "label == %@", title)).firstMatch
    }
}
