import XCTest
@testable import Curatr

final class FakeEntryRepositoryTests: XCTestCase {
    func testSaveRecordsTheEntryAndListIDAndReturnsAnID() async throws {
        let repository = FakeEntryRepository()
        var entry = EntryDraft()
        entry.setName("Padella")
        let listID = ListID()

        let entryID = try await repository.save(entry: entry, to: listID)

        let saved = await repository.savedEntries
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved[0].entry, entry)
        XCTAssertEqual(saved[0].listID, listID)
        XCTAssertNotNil(entryID)
    }

    func testSaveThrowsAScriptedError() async throws {
        struct StubError: Error {}
        let repository = FakeEntryRepository(saveError: StubError())

        do {
            _ = try await repository.save(entry: EntryDraft(), to: ListID())
            XCTFail("Expected save to throw")
        } catch is StubError {
            // expected
        }
        let saved = await repository.savedEntries
        XCTAssertTrue(saved.isEmpty)
    }

    func testLoadReturnsTheListsEntriesNewestFirst() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        _ = try await repository.save(entry: named("Padella"), to: listID)
        _ = try await repository.save(entry: named("Bao"), to: listID)
        _ = try await repository.save(entry: named("Elsewhere"), to: ListID())

        let entries = try await repository.load(listID: listID)

        XCTAssertEqual(entries.map(\.name), ["Bao", "Padella"])
    }

    func testLoadReturnsSeededEntries() async throws {
        let listID = ListID()
        let seeded = Entry(id: EntryID(), name: "Padella", rating: 9, fieldValues: [:])
        let repository = FakeEntryRepository(entriesByListID: [listID: [seeded]])

        let entries = try await repository.load(listID: listID)

        XCTAssertEqual(entries, [seeded])
    }

    func testRetryingASaveDoesNotDuplicateTheEntry() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        let draft = named("Padella")

        _ = try await repository.save(entry: draft, to: listID)
        _ = try await repository.save(entry: draft, to: listID)

        let entries = try await repository.load(listID: listID)
        XCTAssertEqual(entries.map(\.name), ["Padella"])
    }

    func testUpdateIsWhatTheNextLoadReturns() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        var draft = named("Padella")
        _ = try await repository.save(entry: draft, to: listID)

        draft.setName("Padella Borough")
        draft.setRating(9.5)
        try await repository.update(entry: draft)

        let entries = try await repository.load(listID: listID)
        XCTAssertEqual(entries.map(\.name), ["Padella Borough"])
        XCTAssertEqual(entries.first?.rating, 9.5)
    }

    func testUpdatingAnEntryThatIsntThereFailsWithEntryNotFound() async throws {
        let repository = FakeEntryRepository()

        do {
            try await repository.update(entry: named("Nowhere"))
            XCTFail("Expected update to throw")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
    }

    func testDeletedEntriesNoLongerLoadAndCannotBeUpdated() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        let kept = named("Padella")
        let deleted = named("Bao")
        _ = try await repository.save(entry: kept, to: listID)
        let deletedID = try await repository.save(entry: deleted, to: listID)

        try await repository.delete(entryID: deletedID)

        let entries = try await repository.load(listID: listID)
        XCTAssertEqual(entries.map(\.name), ["Padella"])
        do {
            try await repository.update(entry: deleted)
            XCTFail("Expected update of a deleted Entry to throw")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
    }

    func testLoadThrowsAScriptedError() async throws {
        struct StubError: Error {}
        let repository = FakeEntryRepository(loadError: StubError())

        do {
            _ = try await repository.load(listID: ListID())
            XCTFail("Expected load to throw")
        } catch is StubError {
            // expected
        }
    }

    private func named(_ name: String) -> EntryDraft {
        var draft = EntryDraft()
        draft.setName(name)
        return draft
    }
}
