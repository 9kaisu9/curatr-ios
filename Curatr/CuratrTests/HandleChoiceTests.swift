import Supabase
import XCTest
@testable import Curatr

final class HandleChoiceTests: XCTestCase {
    func testAHandleIsSentTrimmedAndLowercase() {
        XCTAssertEqual(HandleChoice.normalized("  Kai_Su2 "), "kai_su2")
    }

    func testOnlyItsShapeIsCheckedHere() {
        XCTAssertNil(HandleChoice.issue(with: "kai_su2"))
        XCTAssertNil(HandleChoice.issue(with: "Support"), "reserved words are the backend's to refuse")
        XCTAssertEqual(HandleChoice.issue(with: "ka"), .tooShort)
        XCTAssertEqual(HandleChoice.issue(with: String(repeating: "k", count: 21)), .tooLong)
        XCTAssertEqual(HandleChoice.issue(with: "kai su"), .invalidCharacters)
        XCTAssertEqual(HandleChoice.issue(with: "kaï"), .invalidCharacters)
    }

    func testTheBackendsHandleCodesSayWhatWentWrong() {
        for (code, expected) in [("CT019", ProfileRepositoryError.handleNotAllowed), ("CT020", .handleTaken), ("CT021", .renamedTooRecently)] {
            let error = PostgrestError(code: code, message: "refused")
            XCTAssertEqual(ProfileRepositoryError.classify(error, otherwise: .saveFailed), expected, code)
        }
    }

    func testOwnProfileDecodesWhatOnlyTheAccountMayKnow() throws {
        let json = #"""
        {"handle": "user_abc1234567", "display_name": null, "bio": null, "picture_photo_id": null,
         "signed_in_name": "Kai Su", "is_public": true, "renamable_from": "2026-11-23T10:15:30.123456+00:00",
         "handle_prompted": false}
        """#

        let own = try JSONDecoder().decode(LoadedOwnProfile.self, from: Data(json.utf8)).ownProfile()

        XCTAssertEqual(own.profile.handle, "user_abc1234567")
        XCTAssertNil(own.profile.displayName)
        XCTAssertEqual(own.signedInName, "Kai Su")
        XCTAssertTrue(own.isPublic)
        XCTAssertEqual(own.renamableFrom?.timeIntervalSince1970 ?? 0, 1_795_428_930.123, accuracy: 0.001)
        XCTAssertFalse(own.handlePrompted)
    }
}
