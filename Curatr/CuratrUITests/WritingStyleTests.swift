import XCTest

/// A List's Voice Entry writing style (#244), on the test Account that owns no Lists: offered when
/// creating a List and starting on the default, then changeable in Edit List, where each choice is
/// still there on coming back. Its effect on Voice Entry itself is `VoiceEntryPromptTests`' and the
/// extraction fixtures'.
final class WritingStyleTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn(as: "New")
    }

    override func tearDown() {
        // Back to signed out, so the Owner tests after this one sign in as Owner.
        guard let app else { return }
        app.terminate()
        app.launch()
        if app.homeScreen.waitForExistence(timeout: 10) { app.signOut() }
    }

    func testTheStyleIsChosenWhenCreatingAListAndChangedInEditList() {
        // A Starter doesn't set it, so this new List starts on the default.
        XCTAssertTrue(app.buttons["Chocolate Bars, Starter"].waitForExistence(timeout: 5))
        app.buttons["Chocolate Bars, Starter"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        tapOnScreen("Next")
        tapOnScreen("Next")

        scrollTo(app.staticTexts["Voice Entry writing style"])
        XCTAssertTrue(style("Just the facts").isSelected, "a new List doesn't start on the default")
        XCTAssertFalse(style("Written up").isSelected)

        scrollTo(style("Written up"))
        style("Written up").tap()
        XCTAssertTrue(style("Written up").isSelected)
        XCTAssertFalse(style("Just the facts").isSelected)
        CuratrUITour.screenshot("writing-style-create-list")
        tapOnScreen("Create List")
        XCTAssertTrue(app.navBarTitle("Chocolate Bars").waitForExistence(timeout: 10), "saving didn't open the new List")

        openEditListsLastPage()
        XCTAssertTrue(style("Written up").isSelected, "the style chosen on Create List wasn't kept")
        CuratrUITour.screenshot("writing-style-edit-list")

        scrollTo(style("Just the facts"))
        style("Just the facts").tap()
        tapOnScreen("Save")
        XCTAssertTrue(app.navBarTitle("Chocolate Bars").waitForExistence(timeout: 10), "saving didn't come back to the List")

        openEditListsLastPage()
        XCTAssertTrue(style("Just the facts").isSelected, "the style changed in Edit List wasn't kept")
    }

    /// The button for one style, which reads as its title and then its description.
    private func style(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func openEditListsLastPage() {
        app.buttons["More"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit List"].waitForExistence(timeout: 5))
        app.buttons["Edit List"].tap()
        tapOnScreen("Next")
        tapOnScreen("Next")
        scrollTo(app.staticTexts["Voice Entry writing style"])
    }

    /// The page scrolls under its floating buttons, so a thing has to be well clear of them to tap.
    private func scrollTo(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        let screen = app.windows.firstMatch.frame
        for _ in 0..<6 where element.frame.maxY > screen.height * 0.7 {
            app.swipeUp(velocity: .slow)
        }
    }

    /// The List flows' pager keeps every page's buttons in the tree, so the one to tap is whichever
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
