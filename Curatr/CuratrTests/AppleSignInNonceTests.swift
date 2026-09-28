import XCTest
@testable import Curatr

final class AppleSignInNonceTests: XCTestCase {
    func testRandomNonceStringHasTheRequestedLength() {
        XCTAssertEqual(AppleSignInNonce.randomNonceString(length: 32).count, 32)
        XCTAssertEqual(AppleSignInNonce.randomNonceString(length: 8).count, 8)
    }

    func testRandomNonceStringOnlyUsesTheDocumentedCharacterSet() {
        let allowed = CharacterSet(charactersIn: "0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        let nonce = AppleSignInNonce.randomNonceString(length: 64)
        XCTAssertTrue(nonce.unicodeScalars.allSatisfy(allowed.contains))
    }

    func testRandomNonceStringIsNotDeterministic() {
        let first = AppleSignInNonce.randomNonceString()
        let second = AppleSignInNonce.randomNonceString()
        XCTAssertNotEqual(first, second)
    }

    func testSha256MatchesAKnownVector() {
        // echo -n "" | shasum -a 256
        XCTAssertEqual(
            AppleSignInNonce.sha256(""),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        // echo -n "abc" | shasum -a 256
        XCTAssertEqual(
            AppleSignInNonce.sha256("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }
}
