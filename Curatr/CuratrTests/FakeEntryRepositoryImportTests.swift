import Supabase
import XCTest
@testable import Curatr

final class FakeEntryRepositoryImportTests: XCTestCase {
    func testAnImportAddsEveryEntryToTheList() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()

        let ids = try await repository.importEntries([named("Padella"), named("Bao")], to: listID)

        let names = try await repository.load(listID: listID).map(\.name)
        XCTAssertEqual(Set(names), ["Padella", "Bao"])
        XCTAssertEqual(ids.count, 2)
    }

    func testAFileLargerThanTheRoomLeftIsRefusedWholeAndAddsNothing() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository(spreadsheetImportRoom: 1)

        let room = try await repository.spreadsheetImportRoom(listID: listID)
        XCTAssertEqual(room, 1)
        do {
            _ = try await repository.importEntries([named("Padella"), named("Bao")], to: listID)
            XCTFail("Expected the import to be refused")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryCapReached)
        }

        let loaded = try await repository.load(listID: listID)
        XCTAssertTrue(loaded.isEmpty)
    }

    func testAFailedImportLeavesNothingBehind() async throws {
        struct StubError: Error {}
        let listID = ListID()
        let repository = FakeEntryRepository(saveError: StubError())

        _ = try? await repository.importEntries([named("Padella")], to: listID)

        let loaded = try await repository.load(listID: listID)
        XCTAssertTrue(loaded.isEmpty)
    }

    func testUndoImportRemovesExactlyTheImportedEntries() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        _ = try await repository.save(entry: named("Typed"), to: listID)
        let imported = try await repository.importEntries([named("Padella"), named("Bao")], to: listID)

        try await repository.undoImport(imported, from: listID)

        let names = try await repository.load(listID: listID).map(\.name)
        XCTAssertEqual(names, ["Typed"])
    }

    func testCT023IsTheImportRefusedForWhoIsAsking() {
        XCTAssertEqual(
            EntryRepositoryError.classify(PostgrestError(code: "CT023", message: "spreadsheet_import_not_allowed"), otherwise: .saveFailed),
            .spreadsheetImportNotAllowed
        )
    }

    private func named(_ name: String) -> EntryDraft {
        var draft = EntryDraft()
        draft.setName(name)
        return draft
    }
}
