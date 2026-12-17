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

    func testRecentEntriesSpanEveryListMostRecentlyChangedFirst() async throws {
        let restaurants = ListID()
        let books = ListID()
        let repository = FakeEntryRepository()
        var padella = named("Padella")
        _ = try await repository.save(entry: padella, to: restaurants)
        _ = try await repository.save(entry: named("Middlemarch"), to: books)
        let baoID = try await repository.save(entry: named("Bao"), to: restaurants)
        padella.setRating(9)
        try await repository.update(entry: padella)
        try await repository.delete(entryID: baoID)

        let recent = try await repository.loadRecent(limit: 10)

        XCTAssertEqual(recent.map(\.entry.name), ["Padella", "Middlemarch"])
        XCTAssertEqual(recent.map(\.listID), [restaurants, books])
        XCTAssertEqual(recent.first?.entry.rating, 9)
    }

    func testRecentEntriesStopAtTheLimit() async throws {
        let repository = FakeEntryRepository()
        for name in ["One", "Two", "Three"] {
            _ = try await repository.save(entry: named(name), to: ListID())
        }

        let recent = try await repository.loadRecent(limit: 2)

        XCTAssertEqual(recent.map(\.entry.name), ["Three", "Two"])
    }

    func testRecentEntriesIncludeSeededOnes() async throws {
        let listID = ListID()
        let seeded = Entry(id: EntryID(), name: "Padella", rating: 9, fieldValues: [:])
        let repository = FakeEntryRepository(entriesByListID: [listID: [seeded]])

        let recent = try await repository.loadRecent(limit: 10)

        XCTAssertEqual(recent, [RecentEntry(listID: listID, entry: seeded)])
    }


    // MARK: Recent Entries' filters (#300)

    func testRecentEntriesFilteredToAListNarrowBeforeTheLimit() async throws {
        let wines = ListID()
        let books = ListID()
        let repository = FakeEntryRepository()
        _ = try await repository.save(entry: named("Barolo"), to: wines)
        _ = try await repository.save(entry: named("Emma"), to: books)
        _ = try await repository.save(entry: named("Middlemarch"), to: books)

        let recent = try await repository.loadRecent(limit: 1, criteria: RecentEntryCriteria(listIDs: [wines]))

        XCTAssertEqual(recent.map(\.entry.name), ["Barolo"])
    }

    func testRecentEntriesFilteredToAddedOrChanged() async throws {
        let repository = FakeEntryRepository()
        var barolo = named("Barolo")
        _ = try await repository.save(entry: barolo, to: ListID())
        _ = try await repository.save(entry: named("Rioja"), to: ListID())
        barolo.setRating(8)
        try await repository.update(entry: barolo)

        let added = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(change: .added))
        let changed = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(change: .changed))

        XCTAssertEqual(added.map(\.entry.name), ["Rioja"])
        XCTAssertEqual(changed.map(\.entry.name), ["Barolo"])
    }

    func testRecentEntriesFilteredToFavoritesAndARatingRange() async throws {
        let repository = FakeEntryRepository()
        var barolo = named("Barolo")
        barolo.setRating(9)
        var rioja = named("Rioja")
        rioja.setRating(6)
        let baroloID = try await repository.save(entry: barolo, to: ListID())
        _ = try await repository.save(entry: rioja, to: ListID())
        _ = try await repository.save(entry: named("Unrated"), to: ListID())
        try await repository.setFavorite(entryID: baroloID, isFavorite: true)

        let favorites = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(favoritesOnly: true))
        let rated = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(ratingMin: 5, ratingMax: 7))

        XCTAssertEqual(favorites.map(\.entry.name), ["Barolo"])
        XCTAssertEqual(rated.map(\.entry.name), ["Rioja"])
    }

    func testRecentEntriesFilteredToThoseChangedSinceAMoment() async throws {
        let repository = FakeEntryRepository()
        _ = try await repository.save(entry: named("Barolo"), to: ListID())
        let since = Date()

        let recent = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(changedSince: since))
        let earlier = try await repository.loadRecent(limit: 10, criteria: RecentEntryCriteria(changedSince: since.addingTimeInterval(-60)))

        XCTAssertEqual(recent, [])
        XCTAssertEqual(earlier.map(\.entry.name), ["Barolo"])
    }

    // MARK: Favorite (#192)

    func testSettingTheMarkIsWhatTheNextLoadReturns() async throws {
        let listID = ListID()
        let repository = FakeEntryRepository()
        let entryID = try await repository.save(entry: named("Bao"), to: listID)

        try await repository.setFavorite(entryID: entryID, isFavorite: true)

        var entries = try await repository.load(listID: listID)
        XCTAssertEqual(entries.first?.isFavorite, true)
        try await repository.setFavorite(entryID: entryID, isFavorite: false)
        entries = try await repository.load(listID: listID)
        XCTAssertEqual(entries.first?.isFavorite, false)
    }

    func testSettingTheMarkIsNotAnEditSoTheEntryKeepsItsPlaceInRecentEntries() async throws {
        let repository = FakeEntryRepository()
        let oldID = try await repository.save(entry: named("Old"), to: ListID())
        _ = try await repository.save(entry: named("New"), to: ListID())

        try await repository.setFavorite(entryID: oldID, isFavorite: true)

        let recent = try await repository.loadRecent(limit: 10)
        XCTAssertEqual(recent.map(\.entry.name), ["New", "Old"])
        XCTAssertEqual(recent.last?.entry.isFavorite, true)
    }

    func testSettingTheMarkOnAnEntryThatIsntThereFailsWithEntryNotFound() async throws {
        let repository = FakeEntryRepository()

        do {
            try await repository.setFavorite(entryID: EntryID(), isFavorite: true)
            XCTFail("Expected setFavorite to throw")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
    }
    private func named(_ name: String) -> EntryDraft {
        var draft = EntryDraft()
        draft.setName(name)
        return draft
    }
}
