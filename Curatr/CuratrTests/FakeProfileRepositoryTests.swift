import XCTest
@testable import Curatr

final class FakeProfileRepositoryTests: XCTestCase {
    func testASavedEditIsWhatLoadsNext() async throws {
        let repository = FakeProfileRepository()
        var edit = ProfileEdit(profile: try await repository.loadOwnProfile())
        edit.displayName = " Kai "
        edit.bio = "Burgers."

        let saved = try await repository.saveOwnProfile(edit)

        XCTAssertEqual(saved, Profile(handle: "kaisu", displayName: "Kai", bio: "Burgers.", picture: nil))
        let reloaded = try await repository.loadOwnProfile()
        XCTAssertEqual(reloaded, saved)
    }

    func testAnEditOverTheLimitsIsRefused() async throws {
        let repository = FakeProfileRepository()
        var edit = ProfileEdit(profile: try await repository.loadOwnProfile())
        edit.bio = String(repeating: "b", count: 161)

        do {
            _ = try await repository.saveOwnProfile(edit)
            XCTFail("expected saveFailed")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .saveFailed)
        }
    }

    func testAnotherProfileIsFoundByItsHandleInAnyCase() async throws {
        let mia = PublicProfile(profile: Profile(handle: "mia", displayName: "Mia", bio: nil, picture: nil), lists: [])
        let repository = FakeProfileRepository(others: [mia])

        let loaded = try await repository.loadProfile(handle: "MIA")

        XCTAssertEqual(loaded, mia)
    }

    func testAHandleNobodyHoldsIsNotFound() async throws {
        do {
            _ = try await FakeProfileRepository().loadProfile(handle: "nobody")
            XCTFail("expected profileNotFound")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .profileNotFound)
        }
    }
}
