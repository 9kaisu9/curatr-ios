import XCTest
@testable import Curatr

final class ProfileEditTests: XCTestCase {
    private let profile = Profile(handle: "kaisu", displayName: "Kai Su", bio: "Burgers, mostly.", picture: nil)

    func testStartsFromTheProfileAsItIs() {
        let edit = ProfileEdit(profile: profile)

        XCTAssertEqual(edit.displayName, "Kai Su")
        XCTAssertEqual(edit.bio, "Burgers, mostly.")
        XCTAssertNil(edit.picture)
        XCTAssertFalse(edit.hasChanges(from: profile))
    }

    func testAProfileWithNoNameOrBioStartsBlank() {
        let edit = ProfileEdit(profile: Profile(handle: "user_ab12cd34ef", displayName: nil, bio: nil, picture: nil))

        XCTAssertEqual(edit.displayName, "")
        XCTAssertEqual(edit.bio, "")
    }

    func testWhatsSavedIsTrimmedAndBlankIsNone() {
        var edit = ProfileEdit(profile: profile)
        edit.displayName = "  Kai  "
        edit.bio = " \n "

        XCTAssertEqual(edit.savedDisplayName, "Kai")
        XCTAssertNil(edit.savedBio)
    }

    func testABioMayBe160CharactersButNoMore() {
        var edit = ProfileEdit(profile: profile)
        edit.bio = String(repeating: "b", count: 160)
        XCTAssertEqual(edit.issues, [])
        XCTAssertEqual(edit.bioCharactersRemaining, 0)

        edit.bio += "b"
        XCTAssertEqual(edit.issues, [.bioTooLong])
        XCTAssertEqual(edit.bioCharactersRemaining, -1)
    }

    func testSurroundingWhitespaceDoesntCountAgainstTheBio() {
        var edit = ProfileEdit(profile: profile)
        edit.bio = "  " + String(repeating: "b", count: 160) + "\n"

        XCTAssertEqual(edit.issues, [])
    }

    /// Counted as Postgres's `char_length` counts, in Unicode scalars, so nothing passes here that
    /// the backend then refuses: 👍🏽 is one character on screen but two scalars.
    func testCharactersAreCountedAsTheBackendCountsThem() {
        var edit = ProfileEdit(profile: profile)
        edit.bio = String(repeating: "👍🏽", count: 80)
        XCTAssertEqual(edit.bioCharactersRemaining, 0)

        edit.bio += "👍🏽"
        XCTAssertEqual(edit.issues, [.bioTooLong])

        edit.displayName = String(repeating: "👍🏽", count: 26)
        XCTAssertTrue(edit.issues.contains(.displayNameTooLong))
    }

    func testADisplayNameMayBe50CharactersButNoMore() {
        var edit = ProfileEdit(profile: profile)
        edit.displayName = String(repeating: "n", count: 50)
        XCTAssertEqual(edit.issues, [])

        edit.displayName += "n"
        XCTAssertEqual(edit.issues, [.displayNameTooLong])
    }

    func testAChangedPictureIsAChange() {
        var edit = ProfileEdit(profile: profile)
        edit.picture = PhotoID()

        XCTAssertTrue(edit.hasChanges(from: profile))
    }

    func testOnlyWhitespaceChangesAreNoChange() {
        var edit = ProfileEdit(profile: profile)
        edit.displayName = "Kai Su "

        XCTAssertFalse(edit.hasChanges(from: profile))
    }

    func testAProfileGoesByItsDisplayNameElseItsHandle() {
        XCTAssertEqual(ProfileSummary(handle: "kaisu", displayName: "Kai Su").name, "Kai Su")
        XCTAssertEqual(ProfileSummary(handle: "kaisu", displayName: nil).name, "@kaisu")
    }
}
