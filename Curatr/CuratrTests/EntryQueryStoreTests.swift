import XCTest
@testable import Curatr

final class EntryQueryStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "EntryQueryStoreTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suiteName)
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAListNeverNarrowedOpensWithNothingApplied() {
        let store = EntryQueryStore(defaults: defaults)

        XCTAssertEqual(store.query(for: ListID()), EntryQuery())
    }

    func testAListReopensWithTheSortFiltersAndSearchItWasLeftWith() {
        let listID = ListID()
        let fieldID = FieldDraft.ID()
        let optionID = FieldOptionDraft.ID()
        let query = EntryQuery(
            search: "bao",
            sorts: [EntrySort(key: .field(fieldID), ascending: true)],
            filters: [
                .ratingRange(min: 7, max: nil),
                .dateRange(fieldID, from: Date(timeIntervalSinceReferenceDate: 0), through: nil),
                .options(fieldID, [optionID]),
            ]
        )

        EntryQueryStore(defaults: defaults).save(query, for: listID)

        XCTAssertEqual(EntryQueryStore(defaults: defaults).query(for: listID), query)
    }

    func testASortByDistanceIsRememberedLikeAnyOther() {
        let listID = ListID()
        let query = EntryQuery(sorts: [EntrySort(key: .distance, ascending: true)])

        EntryQueryStore(defaults: defaults).save(query, for: listID)

        XCTAssertEqual(EntryQueryStore(defaults: defaults).query(for: listID), query)
    }

    func testAListNeverShownAsAMapOpensAsAList() {
        XCTAssertEqual(EntryQueryStore(defaults: defaults).mode(for: ListID()), .list)
    }

    func testEachListReopensInTheModeItWasLeftIn() {
        let restaurants = ListID()
        let films = ListID()

        EntryQueryStore(defaults: defaults).save(.map, for: restaurants)
        EntryQueryStore(defaults: defaults).save(.list, for: films)

        XCTAssertEqual(EntryQueryStore(defaults: defaults).mode(for: restaurants), .map)
        XCTAssertEqual(EntryQueryStore(defaults: defaults).mode(for: films), .list)
    }

    func testTheModeIsKeptApartFromTheQuery() {
        let listID = ListID()
        let store = EntryQueryStore(defaults: defaults)

        store.save(.map, for: listID)
        store.save(EntryQuery(), for: listID)

        XCTAssertEqual(store.mode(for: listID), .map)
    }

    func testAnAreaFilterIsRememberedLikeAnyOther() {
        let listID = ListID()
        let query = EntryQuery(filters: [.area(MapArea(south: 51.50, north: 51.53, west: -0.14, east: -0.07))])

        EntryQueryStore(defaults: defaults).save(query, for: listID)

        XCTAssertEqual(EntryQueryStore(defaults: defaults).query(for: listID), query)
    }

    func testEachListKeepsItsOwnState() {
        let store = EntryQueryStore(defaults: defaults)
        let restaurants = ListID()
        let films = ListID()

        store.save(EntryQuery(search: "bao"), for: restaurants)
        store.save(EntryQuery(sorts: [EntrySort(key: .name, ascending: true)]), for: films)

        XCTAssertEqual(store.query(for: restaurants), EntryQuery(search: "bao"))
        XCTAssertEqual(store.query(for: films), EntryQuery(sorts: [EntrySort(key: .name, ascending: true)]))
    }

    func testClearingEverythingReturnsAListToNothingApplied() {
        let store = EntryQueryStore(defaults: defaults)
        let listID = ListID()

        store.save(EntryQuery(search: "bao"), for: listID)
        store.save(EntryQuery(), for: listID)

        XCTAssertEqual(store.query(for: listID), EntryQuery())
    }

    // MARK: Recent Entries (#300)

    func testRecentEntriesOpenWithNothingAppliedUntilTheyreNarrowed() {
        XCTAssertEqual(EntryQueryStore(defaults: defaults).recentQuery(), RecentEntryQuery())
    }

    func testRecentEntriesReopenWithTheSortAndFiltersTheyWereLeftWith() {
        let query = RecentEntryQuery(
            sorts: [RecentEntrySort(key: .list, ascending: true), RecentEntrySort(key: .rating, ascending: false)],
            filters: [.lists([ListID()]), .favoritesOnly, .changedWithin(.lastSevenDays), .change(.added), .ratingRange(min: 7, max: nil)]
        )

        EntryQueryStore(defaults: defaults).saveRecent(query)

        XCTAssertEqual(EntryQueryStore(defaults: defaults).recentQuery(), query)
    }

    func testRecentEntriesKeepTheirStateApartFromEveryList() {
        let store = EntryQueryStore(defaults: defaults)
        let listID = ListID()

        store.saveRecent(RecentEntryQuery(filters: [.favoritesOnly]))

        XCTAssertEqual(store.query(for: listID), EntryQuery())
        store.saveRecent(RecentEntryQuery())
        XCTAssertEqual(store.recentQuery(), RecentEntryQuery())
    }
}
