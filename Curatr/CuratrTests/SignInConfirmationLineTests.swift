import XCTest
@testable import Curatr

/// Signing in confirms the minimum age of 16 and accepts the Terms, so the sign-in screen has to
/// say both, and link the Terms (#184, #197).
final class SignInConfirmationLineTests: XCTestCase {
    func testSaysSixteenAndTheTerms() {
        let text = String(SignInView.confirmationLine.characters)
        XCTAssertEqual(text, "By continuing you confirm you're 16 or older and agree to the Terms.")
    }

    func testOnlyTermsLinksToTheTerms() {
        let linked = SignInView.confirmationLine.runs
            .filter { $0.link != nil }
            .map { (String(SignInView.confirmationLine[$0.range].characters), $0.link) }
        XCTAssertEqual(linked.count, 1)
        XCTAssertEqual(linked.first?.0, "Terms")
        XCTAssertEqual(linked.first?.1, URL(string: "https://getcuratr.app/terms"))
    }
}
