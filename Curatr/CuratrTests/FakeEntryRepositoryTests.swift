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
}
