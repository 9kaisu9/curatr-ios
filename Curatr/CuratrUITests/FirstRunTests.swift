import XCTest

/// First run (#179), on the test Account that owns no Lists: the Starters on home, one filling in
/// Create List, saving landing inside the new List, and that empty List leading with speaking — a
/// sentence to try from its own Schema and what's free.
final class FirstRunTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn(as: "New", largestText: name.contains("LargestText"))
    }

    override func tearDown() {
        // Back to signed out, so the Owner tests after this one sign in as Owner.
        guard let app else { return }
        app.terminate()
        app.launch()
        if app.homeScreen.waitForExistence(timeout: 10) { app.signOut() }
    }

    /// Describe a List (#245) sits beside the Starters, and opens Create List with it already up.
    func testDescribeAListIsOfferedBesideTheStarters() {
        let describe = app.buttons["Describe a List"]
        XCTAssertTrue(describe.waitForExistence(timeout: 5), "Describe a List isn't beside the Starters")
        describe.tap()

        let allow = app.buttons["Allow Describe a List"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "Describe a List didn't open over Create List")
        allow.tap()
        XCTAssertTrue(app.buttons["Propose a List"].waitForExistence(timeout: 5))
    }

    func testAStarterFillsInCreateListAndTheNewListLeadsWithSpeaking() {
        XCTAssertTrue(app.staticTexts["Start your first List"].waitForExistence(timeout: 5), "home doesn't offer the Starters")
        for name in ["Restaurants", "Daily Journal", "Chocolate Bars", "Public Toilets", "Concerts", "Dogs I've Met"] {
            XCTAssertTrue(app.buttons["\(name), Starter"].exists, "\(name) isn't offered")
        }
        XCTAssertTrue(app.buttons["Start from Scratch"].exists)
        CuratrUITour.screenshot("first-run-starters")

        app.buttons["Chocolate Bars, Starter"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "Chocolate Bars", "the Starter's Name isn't filled in")
        CuratrUITour.screenshot("first-run-create-list")

        tapOnScreen("Next")
        let cocoa = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR value == %@", "Cocoa %", "Cocoa %")).firstMatch
        XCTAssertTrue(cocoa.waitForExistence(timeout: 5), "the Starter's Fields aren't filled in")
        CuratrUITour.screenshot("first-run-create-list-fields")
        tapOnScreen("Next")
        tapOnScreen("Create List")

        // Saved, it lands inside the new List, not back on home.
        XCTAssertTrue(app.navBarTitle("Chocolate Bars").waitForExistence(timeout: 10), "saving didn't open the new List")
        XCTAssertTrue(app.buttons["Speak an Entry"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Try saying: \u{201C}This one, 8 out of 10, Dark, cocoa 30%, Nuts\u{201D}"].exists,
                      "the sentence to try isn't the List's own")
        XCTAssertTrue(app.staticTexts["You have 20 free Voice Entries"].waitForExistence(timeout: 5), "what's free isn't said")
        XCTAssertTrue(app.buttons["Type Instead"].exists)
        CuratrUITour.screenshot("first-run-empty-list")

        // Typing instead is plain Add Entry, recording nothing.
        let typeInstead = app.buttons["Type Instead"]
        XCTAssertTrue(typeInstead.waitForExistence(timeout: 5))
        typeInstead.tap()
        XCTAssertTrue(app.staticTexts["Add Entry"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Voice Entry"].exists, "typing opened Voice Entry")
        app.buttons["Close"].firstMatch.tap()

        // Speaking goes down the mic's path at once: here, the consent the fake hasn't been given.
        app.buttons["Speak an Entry"].tap()
        let consent = app.buttons["Not Now"]
        XCTAssertTrue(consent.waitForExistence(timeout: 5), "Speak didn't ask for consent first")
        CuratrUITour.screenshot("first-run-speak-consent")

        // Saying yes goes straight on to Voice Entry, waiting for a tap on the record button.
        app.buttons["Allow Voice Entry"].tap()
        XCTAssertTrue(app.buttons["Start recording"].waitForExistence(timeout: 10), "Speak didn't open Voice Entry")
        XCTAssertFalse(app.buttons["Stop recording"].exists, "Speak started recording without a tap")
        CuratrUITour.screenshot("first-run-speak-voice-entry")

        // Leave Voice Entry and Add Entry, back to the still-empty List.
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Add Entry"].waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Speak an Entry"].waitForExistence(timeout: 5))

        // Consent given now, Speak goes straight to Voice Entry: no sheet in between.
        app.buttons["Speak an Entry"].tap()
        XCTAssertTrue(app.buttons["Start recording"].waitForExistence(timeout: 10), "a second Speak didn't open Voice Entry")
        XCTAssertFalse(app.buttons["Stop recording"].exists, "a second Speak started recording without a tap")
    }

    func testTheStartersAndTheEmptyListAtTheLargestText() {
        XCTAssertTrue(app.buttons["Restaurants, Starter"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("first-run-starters-largest-text")

        app.buttons["Daily Journal, Starter"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("first-run-create-list-largest-text")
        tapOnScreen("Next")
        tapOnScreen("Next")
        tapOnScreen("Create List")
        XCTAssertTrue(app.buttons["Speak an Entry"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Try saying: \u{201C}This one, 8 out of 10, yesterday, Great, Work\u{201D}"].exists)
        XCTAssertTrue(app.staticTexts["You have 20 free Voice Entries"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("first-run-empty-list-largest-text")
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground on the empty List")
    }

    /// The Create List pager keeps every page's buttons in the tree, so the one to tap is whichever
    /// is on screen.
    private func tapOnScreen(_ label: String) {
        // Let a page turn finish, so the buttons read are the ones staying.
        Thread.sleep(forTimeInterval: 1)
        let screen = app.windows.firstMatch.frame
        let button = app.buttons.matching(identifier: label).allElementsBoundByIndex.first {
            screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        }
        XCTAssertNotNil(button, "no \(label) on screen")
        button?.tap()
    }
}
