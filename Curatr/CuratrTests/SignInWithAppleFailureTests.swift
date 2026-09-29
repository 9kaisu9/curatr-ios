import AuthenticationServices
import XCTest
@testable import Curatr

final class SignInWithAppleFailureTests: XCTestCase {
    func testClassifyReturnsCancelledForAnASAuthorizationCancelledError() {
        let error = ASAuthorizationError(.canceled)
        XCTAssertEqual(SignInWithAppleFailure.classify(error), .cancelled)
    }

    func testClassifyReturnsFailedForOtherASAuthorizationErrors() {
        XCTAssertEqual(SignInWithAppleFailure.classify(ASAuthorizationError(.failed)), .failed)
        XCTAssertEqual(SignInWithAppleFailure.classify(ASAuthorizationError(.unknown)), .failed)
    }

    func testClassifyReturnsFailedForAnUnrelatedError() {
        struct StubError: Error {}
        XCTAssertEqual(SignInWithAppleFailure.classify(StubError()), .failed)
    }

    func testEachCaseHasADistinctMessage() {
        XCTAssertNotEqual(SignInWithAppleFailure.cancelled.message, SignInWithAppleFailure.failed.message)
    }
}
