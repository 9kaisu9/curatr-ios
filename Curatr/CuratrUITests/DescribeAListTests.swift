import XCTest

/// Describe a List (#245), against the fake proposer: it proposes "<first three words>" with three
/// Fields, fails on a description containing "fail", and meets the day's limit on one containing
/// "limit". The fake consent starts undecided, so the first Describe a List asks.
final class DescribeAListTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testADescriptionFillsInCreateListAndDescribingAgainReplacesIt() {
        app.buttons["New List"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        app.buttons["Describe a List"].tap()

        let allow = app.buttons["Allow Describe a List"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "Describe a List didn't ask for consent first")
        CuratrUITour.screenshot("describe-a-list-consent")
        allow.tap()

        describe("ramen shops downtown")
        XCTAssertTrue(nameIs("Ramen Shops Downtown"), "the proposal didn't fill in the Name")
        CuratrUITour.screenshot("describe-a-list-proposed")

        // Once consented, describing again goes straight to the box, and replaces the proposal.
        app.buttons["Describe Again"].tap()
        describe("sunny swimming lakes", replacing: true)
        XCTAssertTrue(nameIs("Sunny Swimming Lakes"), "describing again didn't replace the proposal: \(String(describing: nameField.value))")
    }

    func testAFailedProposalStartsBlankAndKeepsTheDescription() {
        app.buttons["New List"].tap()
        app.buttons["Describe a List"].tap()
        app.buttons["Allow Describe a List"].tap()

        describe("this one will fail")
        let message = app.staticTexts["Couldn't propose a List, start from here"]
        XCTAssertTrue(message.waitForExistence(timeout: 5), "a failure didn't say so")
        XCTAssertEqual(nameField.value as? String, "e.g. Favorite Restaurants", "a failure didn't leave the builder blank")
        CuratrUITour.screenshot("describe-a-list-failed")

        app.buttons["Describe a List"].tap()
        let text = app.textViews["describe-list-text"].exists ? app.textViews["describe-list-text"] : app.textFields["describe-list-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertEqual(text.value as? String, "this one will fail", "the typed description didn't stay in the box")
    }

    func testTheDaysLimitSaysSo() {
        app.buttons["New List"].tap()
        app.buttons["Describe a List"].tap()
        app.buttons["Allow Describe a List"].tap()

        describe("past the limit")
        XCTAssertTrue(
            app.staticTexts["You've described 10 Lists today, try again tomorrow"].waitForExistence(timeout: 5),
            "the limit didn't say so"
        )
        XCTAssertTrue(app.buttons["Need an idea? Use a Starter"].exists, "Starters stopped working at the limit")
    }

    func testDecliningConsentLeavesCreateListUsableAndAsksAgain() {
        app.buttons["New List"].tap()
        app.buttons["Describe a List"].tap()
        let notNow = app.buttons["Not Now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 5))
        notNow.tap()

        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Describe a List"].waitForExistence(timeout: 5), "Describe a List went away")
        nameField.tap()
        nameField.typeText("Typed by hand")
        XCTAssertTrue(nameIs("Typed by hand"), "Create List wasn't usable after declining")

        app.buttons["Describe a List"].tap()
        XCTAssertTrue(app.buttons["Allow Describe a List"].waitForExistence(timeout: 5), "it didn't ask again")
    }

    // MARK: Helpers

    private var nameField: XCUIElement { app.textFields.firstMatch }

    /// Types `description` into Describe a List and proposes it.
    private func describe(_ description: String, replacing: Bool = false) {
        let propose = app.buttons["Propose a List"]
        XCTAssertTrue(propose.waitForExistence(timeout: 5), "Describe a List didn't open")
        let text = app.textViews["describe-list-text"].exists ? app.textViews["describe-list-text"] : app.textFields["describe-list-text"]
        // The cursor goes at the very end, so deleting clears what was described last time.
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.95)).tap()
        if replacing, let current = text.value as? String, !current.isEmpty {
            text.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        }
        text.typeText(description)
        propose.tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 10))
    }

    private func nameIs(_ name: String) -> Bool {
        let predicate = NSPredicate(format: "value == %@", name)
        return XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: nameField)], timeout: 5) == .completed
    }
}
