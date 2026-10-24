import XCTest
@testable import Curatr

final class FakeProfileRepositoryTests: XCTestCase {
    func testASavedEditIsWhatLoadsNext() async throws {
        let repository = FakeProfileRepository()
        var edit = ProfileEdit(profile: try await repository.loadOwnProfile().profile)
        edit.displayName = " Kai "
        edit.bio = "Burgers."

        let saved = try await repository.saveOwnProfile(edit)

        XCTAssertEqual(saved.profile, Profile(handle: "user_k4i5u7x2qa", displayName: "Kai", bio: "Burgers.", picture: nil))
        let reloaded = try await repository.loadOwnProfile()
        XCTAssertEqual(reloaded, saved)
    }

    func testAnEditOverTheLimitsIsRefused() async throws {
        let repository = FakeProfileRepository()
        var edit = ProfileEdit(profile: try await repository.loadOwnProfile().profile)
        edit.bio = String(repeating: "b", count: 161)

        do {
            _ = try await repository.saveOwnProfile(edit)
            XCTFail("expected saveFailed")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .saveFailed)
        }
    }

    func testANewAccountGoesByARandomHandleWithNoNameButKnowsItsSignInName() async throws {
        let own = try await FakeProfileRepository().loadOwnProfile()

        XCTAssertTrue(own.profile.handle.hasPrefix("user_"))
        XCTAssertNil(own.profile.displayName)
        XCTAssertEqual(own.signedInName, "Kai Su")
        XCTAssertFalse(own.isPublic)
    }

    func testAHandleIsPickedTrimmedAndLowercaseAndCountsAsPrompted() async throws {
        let repository = FakeProfileRepository()

        let saved = try await repository.setHandle("  KaiSu ")

        XCTAssertEqual(saved.profile.handle, "kaisu")
        XCTAssertTrue(saved.handlePrompted)
        XCTAssertNil(saved.renamableFrom, "a private Profile renames freely")
    }

    func testAHandleAnotherAccountHasIsTaken() async throws {
        let mia = PublicProfile(profile: Profile(handle: "mia", displayName: "Mia", bio: nil, picture: nil), lists: [])

        do {
            _ = try await FakeProfileRepository(others: [mia]).setHandle("mia")
            XCTFail("expected handleTaken")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .handleTaken)
        }
    }

    func testAPublicProfileWaitsThirtyDaysBetweenRenames() async throws {
        var own = try await FakeProfileRepository().loadOwnProfile()
        own.isPublic = true
        let repository = FakeProfileRepository(own: own)

        let renamed = try await repository.setHandle("kaisu")
        XCTAssertNotNil(renamed.renamableFrom)
        do {
            _ = try await repository.setHandle("kaisu_again")
            XCTFail("expected renamedTooRecently")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .renamedTooRecently)
        }
    }

    func testOwnProfileIsNotFoundWhileItIsNotPublic() async throws {
        let repository = FakeProfileRepository()
        let handle = try await repository.loadOwnProfile().profile.handle

        do {
            _ = try await repository.loadProfile(handle: handle)
            XCTFail("expected profileNotFound")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .profileNotFound)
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
