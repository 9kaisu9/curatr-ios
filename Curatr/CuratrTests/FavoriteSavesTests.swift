import XCTest
@testable import Curatr

@MainActor
final class FavoriteSavesTests: XCTestCase {
    private struct StubError: Error {}

    private let listID = ListID()
    private let entry = Entry(id: EntryID(), name: "Padella", rating: 9, fieldValues: [:])

    func testATapShowsAtOnceAndIsSaved() async throws {
        let repository = FakeEntryRepository(entriesByListID: [listID: [entry]])
        let saves = FavoriteSaves(repository: repository)
        var shown = false
        var saved = false

        let save = saves.set(
            true, entryID: entry.id, read: { shown }, write: { shown = $0 },
            onSaved: { saved = true }, onFailure: { _ in XCTFail("Should save") }
        )
        XCTAssertTrue(shown)
        await save.value

        XCTAssertTrue(saved)

        let stored = try await repository.load(listID: listID)
        XCTAssertEqual(stored.first?.isFavorite, true)
    }

    func testAFailedSavePutsTheMarkBackAndSaysWhy() async {
        let repository = FakeEntryRepository(entriesByListID: [listID: [entry]], setFavoriteError: StubError())
        let saves = FavoriteSaves(repository: repository)
        var shown = false
        var failure: Error?

        await saves.set(true, entryID: entry.id, read: { shown }, write: { shown = $0 }, onFailure: { failure = $0 }).value

        XCTAssertFalse(shown)
        XCTAssertTrue(failure is StubError)
    }

    func testAFailedSaveLeavesALaterTapAlone() async {
        let repository = FakeEntryRepository(entriesByListID: [listID: [entry]], setFavoriteError: StubError())
        let saves = FavoriteSaves(repository: repository)
        var shown = false

        let first = saves.set(true, entryID: entry.id, read: { shown }, write: { shown = $0 }, onFailure: { _ in })
        // Tapped again before the first save came back: the mark is already off, as the user left it.
        shown = false
        await first.value

        XCTAssertFalse(shown)
    }

    func testTheLastTapIsWhatsStored() async throws {
        let repository = FakeEntryRepository(entriesByListID: [listID: [entry]])
        let saves = FavoriteSaves(repository: repository)
        var shown = false

        saves.set(true, entryID: entry.id, read: { shown }, write: { shown = $0 }, onFailure: { _ in })
        saves.set(false, entryID: entry.id, read: { shown }, write: { shown = $0 }, onFailure: { _ in })
        await saves.set(true, entryID: entry.id, read: { shown }, write: { shown = $0 }, onFailure: { _ in }).value

        let stored = try await repository.load(listID: listID)
        XCTAssertEqual(stored.first?.isFavorite, true)
    }
}
