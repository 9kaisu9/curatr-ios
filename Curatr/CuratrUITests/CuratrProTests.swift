import XCTest

/// Curatr Pro's one paywall (#249), on the Owner test Account, whose fake Trial Grant is spent and
/// who owns 2 Lists: the reason it opens with from Voice Entry and from the List limit, Create List
/// opening on the paywall before anything is filled in, and the Curatr Pro row on Your Profile
/// before and after subscribing. A fake purchase lasts the run, so each test launches afresh.
final class CuratrProTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        app?.terminate()
    }

    func testThePaywallSaysVoiceEntriesAreUsedUp() {
        app = CuratrUITour.launchSignedIn()
        app.openList("Coffee Spots")
        app.buttons["Add Entry"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Record a Voice Entry"].waitForExistence(timeout: 5))
        app.buttons["Record a Voice Entry"].tap()
        let allow = app.buttons["Allow Voice Entry"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }

        assertPaywall(reason: "You've used the Voice Entries you had to try")
        XCTAssertTrue(app.staticTexts["Typing an Entry is always free."].exists)
        CuratrUITour.screenshot("paywall-voice-entry")
    }

    func testAtTheListLimitCreateListOpensOnThePaywallAndSubscribingCarriesOn() {
        app = CuratrUITour.launchSignedIn(arguments: ["-fakeListLimit", "2"])
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.buttons["New List"].firstMatch.tap()

        assertPaywall(reason: "You have 2 Lists, the most without Curatr Pro")
        XCTAssertTrue(app.staticTexts["Every List you have stays yours to open, edit, share and add to."].exists)
        XCTAssertFalse(app.staticTexts["Create List"].exists, "Create List opened before the paywall")
        CuratrUITour.screenshot("paywall-list-limit")

        app.buttons["$4.99 a month"].tap()
        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5), "subscribing didn't carry on into Create List")
    }

    func testBelowTheListLimitCreateListOpensAtOnce() {
        app = CuratrUITour.launchSignedIn()
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.buttons["New List"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Create List"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["paywall-reason"].exists, "the paywall opened below the List limit")
    }

    func testTheProfileOffersCuratrProAndThenShowsItsStatus() {
        app = CuratrUITour.launchSignedIn()
        app.buttons["Your Profile"].tap()
        let status = app.staticTexts["curatr-pro-status"]
        scrollTo(status)
        XCTAssertEqual(status.label, "No List limit. 100 Voice Entries every month. Export and import spreadsheets.")
        CuratrUITour.screenshot("profile-curatr-pro-unsubscribed")

        app.buttons["Subscribe"].tap()
        assertPaywall(reason: "Get more from Curatr")
        XCTAssertTrue(app.links["Terms of Use"].exists || app.buttons["Terms of Use"].exists)
        XCTAssertTrue(app.links["Privacy Policy"].exists || app.buttons["Privacy Policy"].exists)
        CuratrUITour.screenshot("paywall-profile")
        app.buttons["$4.99 a month"].tap()

        XCTAssertTrue(app.navBarTitle("Your Profile").waitForExistence(timeout: 5))
        let subscribed = NSPredicate(format: "label == %@", "On. 100 of 100 Voice Entries left this month.")
        expectation(for: subscribed, evaluatedWith: status)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.buttons["Subscribe"].exists, "a subscriber is still offered Subscribe")
        scrollTo(status)
        CuratrUITour.screenshot("profile-curatr-pro-subscribed")
    }

    private func assertPaywall(reason: String, file: StaticString = #filePath, line: UInt = #line) {
        let headline = app.staticTexts["paywall-reason"]
        XCTAssertTrue(headline.waitForExistence(timeout: 5), "the paywall didn't open", file: file, line: line)
        XCTAssertEqual(headline.label, reason, file: file, line: line)
        XCTAssertTrue(app.staticTexts["Curatr Pro includes"].exists, "the paywall doesn't say what's included", file: file, line: line)
        XCTAssertTrue(app.staticTexts["No List limit"].exists, file: file, line: line)
        XCTAssertTrue(app.buttons["$4.99 a month"].waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(app.buttons["$49.99 a year"].exists, file: file, line: line)
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !element.isHittable {
            app.swipeUp()
        }
    }
}
