import XCTest

final class SignInTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The screen the rest of the tour signs in past, for its screenshot in each appearance.
    func testSignedOutShowsSignIn() {
        let app = CuratrUITour.launchSignedIn()
        app.signOut()
        XCTAssertTrue(app.buttons["Sign in as a test Account (DEBUG)"].exists)
        CuratrUITour.screenshot("sign-in")
    }
}
