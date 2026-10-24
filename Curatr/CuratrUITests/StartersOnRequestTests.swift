import XCTest

/// Starters once an Account has Lists (#179's amendment): "Use a Starter" on Create List's first
/// page, asking before it replaces anything, and a long-press on "+" — while a tap stays blank.
final class StartersOnRequestTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testUseAStarterFillsInCreateListAndAsksBeforeReplacing() {
        // A tap on "+" is still the blank builder.
        app.buttons["New List"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "e.g. Favorite Restaurants", "a tap on + didn't open a blank List")
        CuratrUITour.screenshot("starters-on-request-create-list")

        app.buttons["Need an idea? Use a Starter"].tap()
        XCTAssertTrue(app.buttons["Hot Sauces, Starter"].waitForExistence(timeout: 5), "the Starters didn't open")
        CuratrUITour.screenshot("starters-on-request-gallery")
        app.buttons["Hot Sauces, Starter"].tap()
        XCTAssertTrue(nameIs("Hot Sauces"), "the Starter didn't fill in the List")

        // Over something already filled in, it asks first — and Cancel keeps it.
        app.buttons["Need an idea? Use a Starter"].tap()
        app.buttons["Hikes, Starter"].tap()
        let replace = app.dialogButton("Replace")
        XCTAssertTrue(replace.waitForExistence(timeout: 5), "picking over a filled-in List didn't ask")
        CuratrUITour.screenshot("starters-on-request-replace")
        app.dialogButton("Cancel").tap()
        XCTAssertTrue(nameIs("Hot Sauces"), "Cancel replaced it anyway")

        app.buttons["Need an idea? Use a Starter"].tap()
        app.buttons["Hikes, Starter"].tap()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.tap()
        XCTAssertTrue(nameIs("Hikes"), "Replace didn't fill in the new Starter")
    }

    func testLongPressingPlusOpensTheStarters() {
        app.buttons["New List"].press(forDuration: 0.8)
        let doner = app.buttons["Döner, Starter"]
        XCTAssertTrue(doner.waitForExistence(timeout: 5), "a long-press on + didn't open the Starters")
        XCTAssertFalse(app.staticTexts["Create List"].exists, "the long-press opened a blank Create List too")
        doner.tap()

        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5), "picking didn't open Create List")
        XCTAssertTrue(nameIs("Döner"))
    }

    private var nameField: XCUIElement { app.textFields.firstMatch }

    private func nameIs(_ name: String) -> Bool {
        let predicate = NSPredicate(format: "value == %@", name)
        return XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: nameField)], timeout: 5) == .completed
    }
}
