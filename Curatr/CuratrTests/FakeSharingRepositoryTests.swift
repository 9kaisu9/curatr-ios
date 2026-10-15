import XCTest
@testable import Curatr

final class FakeSharingRepositoryTests: XCTestCase {
    private let listID = ListID()

    private func preview(permission: Permission = .view) -> SharedListPreview {
        SharedListPreview(
            listID: listID,
            permission: permission,
            details: ListDetails(name: "Coffee"),
            schema: SchemaDraft(),
            entries: []
        )
    }

    func testAGeneratedGrantLinkOpensItsListAtItsPermission() async throws {
        let source = preview()
        let repository = FakeSharingRepository(previewSource: { _ in source })

        let link = try await repository.createGrantLink(for: listID, permission: .edit)
        let opened = try await repository.open(link)

        XCTAssertEqual(opened.listID, listID)
        XCTAssertEqual(opened.permission, .edit)
    }

    func testEveryGeneratedGrantLinkIsItsOwn() async throws {
        let repository = FakeSharingRepository()

        let first = try await repository.createGrantLink(for: listID, permission: .view)
        let second = try await repository.createGrantLink(for: listID, permission: .view)

        XCTAssertNotEqual(first, second)
    }

    func testAnUnknownLinkIsLinkNotFound() async {
        let repository = FakeSharingRepository()

        do {
            _ = try await repository.open(.grant(token: "nope"))
            XCTFail("expected linkNotFound")
        } catch {
            XCTAssertEqual(error as? SharingRepositoryError, .linkNotFound)
        }
    }

    func testWatchingThroughALinkAddsItsListToTheWatchedListsAtItsPermission() async throws {
        let link = SharingLink.grant(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview(permission: .edit)])

        let watchedID = try await repository.watch(link)
        let watched = try await repository.loadWatchedLists()

        XCTAssertEqual(watchedID, listID)
        XCTAssertEqual(watched, [.available(ListSummary(id: listID, details: ListDetails(name: "Coffee"), access: .watching(.edit, invited: true)))])
    }

    func testWatchingAgainAfterDismissingPutsTheListBack() async throws {
        let link = SharingLink.grant(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview()])

        _ = try await repository.watch(link)
        try await repository.dismissWatch(of: listID)
        _ = try await repository.watch(link)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched.map(\.id), [listID])
    }

    func testAShareLinkCanBeWatchedThroughMoreThanOnce() async throws {
        let link = SharingLink.shareLink(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview()])

        _ = try await repository.watch(link)
        _ = try await repository.watch(link)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched.count, 1)
    }

    func testRevokingAGrantLeavesEveryoneElses() async throws {
        let vera = Membership.Grant(accountID: AccountID(rawValue: UUID()), name: "Vera", permission: .view)
        let ed = Membership.Grant(accountID: AccountID(rawValue: UUID()), name: "Ed", permission: .edit)
        let repository = FakeSharingRepository(membershipByListID: [listID: Membership(grants: [vera, ed])])

        try await repository.revokeGrant(on: listID, from: vera.accountID)

        let membership = try await repository.loadMembership(for: listID)
        XCTAssertEqual(membership.grants, [ed])
    }

    func testAListWatchedThroughItsShareLinkIsntInvited() async throws {
        let link = SharingLink.shareLink(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview()])

        _ = try await repository.watch(link)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched, [.available(ListSummary(id: listID, details: ListDetails(name: "Coffee"), access: .watching(.view, invited: false)))])
    }

    func testLeavingAListReachedThroughAGrantTakesItAwayForGood() async throws {
        let link = SharingLink.grant(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview(permission: .edit)])
        _ = try await repository.watch(link)

        try await repository.leave(listID)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched, [])
        do {
            _ = try await repository.watch(link)
            XCTFail("the invite they claimed brought them back")
        } catch {
            XCTAssertEqual(error as? SharingRepositoryError, .linkNotFound)
        }
    }

    func testStoppingWatchingThroughAShareLinkCanBeUndoneThroughItAgain() async throws {
        let link = SharingLink.shareLink(token: "abc")
        let repository = FakeSharingRepository(previewsByLink: [link: preview()])
        _ = try await repository.watch(link)

        try await repository.leave(listID)
        _ = try await repository.watch(link)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched.map(\.id), [listID])
    }

    func testDismissingADeadTileRemovesIt() async throws {
        let repository = FakeSharingRepository(watchedLists: [.unavailable(listID: listID, name: "Coffee")])

        try await repository.dismissWatch(of: listID)

        let watched = try await repository.loadWatchedLists()
        XCTAssertEqual(watched, [])
    }
}
