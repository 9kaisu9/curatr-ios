import XCTest
@testable import Curatr

final class RecentEntryQueryTests: XCTestCase {
    private let wines = RecentEntryQueryTests.list("Wines")
    private let books = RecentEntryQueryTests.list("Books")

    // MARK: Sort

    func testWithNothingAppliedRecentEntriesKeepTheirMostRecentlyChangedOrder() {
        let rows = [row("Padella", in: wines), row("Middlemarch", in: books), row("Barolo", in: wines)]

        let shown = RecentEntryQuery().sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Padella", "Middlemarch", "Barolo"])
    }

    func testSortingByListGroupsEntriesByTheirListsNameKeepingEachGroupMostRecentFirst() {
        let rows = [row("Barolo", in: wines), row("Middlemarch", in: books), row("Rioja", in: wines), row("Emma", in: books)]

        let shown = RecentEntryQuery(sorts: [RecentEntrySort(key: .list, ascending: true)]).sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Middlemarch", "Emma", "Barolo", "Rioja"])
    }

    func testSortingByNameZToA() {
        let rows = [row("Barolo", in: wines), row("Rioja", in: wines), row("Emma", in: books)]

        let shown = RecentEntryQuery(sorts: [RecentEntrySort(key: .name, ascending: false)]).sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Rioja", "Emma", "Barolo"])
    }

    func testSortingByRatingPutsEntriesWithoutOneLastWhicheverWayItRuns() {
        let rows = [row("Unrated", in: books), row("Barolo", in: wines, rating: 7), row("Rioja", in: wines, rating: 9)]

        let highest = RecentEntryQuery(sorts: [RecentEntrySort(key: .rating, ascending: false)]).sort(rows)
        let lowest = RecentEntryQuery(sorts: [RecentEntrySort(key: .rating, ascending: true)]).sort(rows)

        XCTAssertEqual(highest.map(\.recent.entry.name), ["Rioja", "Barolo", "Unrated"])
        XCTAssertEqual(lowest.map(\.recent.entry.name), ["Barolo", "Rioja", "Unrated"])
    }

    func testSortingByDateAddedOrdersByWhenEachEntryWasAddedNotLastChanged() {
        let rows = [
            row("Edited today, added last year", in: wines, addedAt: Date(timeIntervalSinceReferenceDate: 0)),
            row("Added yesterday", in: books, addedAt: Date(timeIntervalSinceReferenceDate: 2_000)),
            row("Added last month", in: wines, addedAt: Date(timeIntervalSinceReferenceDate: 1_000)),
        ]

        let shown = RecentEntryQuery(sorts: [RecentEntrySort(key: .dateAdded, ascending: false)]).sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Added yesterday", "Added last month", "Edited today, added last year"])
    }

    func testSortingByLastChangedOldestFirstReversesTheFetchedOrder() {
        let rows = [row("Newest", in: wines), row("Middle", in: books), row("Oldest", in: wines)]

        let shown = RecentEntryQuery(sorts: [RecentEntrySort(key: .lastChanged, ascending: true)]).sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Oldest", "Middle", "Newest"])
    }

    func testEachFactorOnlyOrdersEntriesTiedOnEveryFactorAboveIt() {
        let rows = [
            row("Barolo", in: wines, rating: 8),
            row("Emma", in: books, rating: 9),
            row("Rioja", in: wines, rating: 9),
        ]

        let shown = RecentEntryQuery(sorts: [
            RecentEntrySort(key: .rating, ascending: false),
            RecentEntrySort(key: .list, ascending: false),
        ]).sort(rows)

        XCTAssertEqual(shown.map(\.recent.entry.name), ["Rioja", "Emma", "Barolo"])
    }

    // MARK: Criteria

    func testWithNoFiltersTheServerIsAskedForEveryRecentEntry() {
        XCTAssertEqual(RecentEntryQuery().criteria(now: Date(), calendar: .current), RecentEntryCriteria())
    }

    func testEachFilterBecomesItsCriterion() {
        let query = RecentEntryQuery(filters: [
            .lists([wines.id, books.id]),
            .favoritesOnly,
            .change(.changed),
            .ratingRange(min: 7, max: nil),
        ])

        let criteria = query.criteria(now: Date(), calendar: .current)

        XCTAssertEqual(criteria, RecentEntryCriteria(
            listIDs: [wines.id, books.id],
            favoritesOnly: true,
            change: .changed,
            ratingMin: 7,
            ratingMax: nil
        ))
    }

    func testAFilterAddedButNotYetSetNarrowsNothing() {
        let query = RecentEntryQuery(filters: [.lists([]), .ratingRange(min: nil, max: nil)])

        XCTAssertEqual(query.criteria(now: Date(), calendar: .current), RecentEntryCriteria())
    }

    func testTodayMeansSinceTheStartOfTheLocalDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = ISO8601DateFormatter().date(from: "2026-12-17T15:30:00Z")!

        let criteria = RecentEntryQuery(filters: [.changedWithin(.today)]).criteria(now: now, calendar: calendar)

        XCTAssertEqual(criteria.changedSince, ISO8601DateFormatter().date(from: "2026-12-16T23:00:00Z"))
    }

    func testTheLastSevenAndThirtyDaysCountBackFromNow() {
        let now = ISO8601DateFormatter().date(from: "2026-12-17T15:30:00Z")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!

        let week = RecentEntryQuery(filters: [.changedWithin(.lastSevenDays)]).criteria(now: now, calendar: calendar)
        let month = RecentEntryQuery(filters: [.changedWithin(.lastThirtyDays)]).criteria(now: now, calendar: calendar)

        XCTAssertEqual(week.changedSince, ISO8601DateFormatter().date(from: "2026-12-10T15:30:00Z"))
        XCTAssertEqual(month.changedSince, ISO8601DateFormatter().date(from: "2026-11-17T15:30:00Z"))
    }

    // MARK: Lists that are gone

    func testAListsFilterForgetsListsTheAccountNoLongerHas() {
        let gone = ListID()
        var query = RecentEntryQuery(filters: [.lists([wines.id, gone])])

        let changed = query.forgetLists(notIn: [wines, books])

        XCTAssertTrue(changed)
        XCTAssertEqual(query.filters, [.lists([wines.id])])
    }

    func testForgettingNothingLeavesTheQueryAsItWas() {
        var query = RecentEntryQuery(filters: [.lists([wines.id]), .favoritesOnly])

        XCTAssertFalse(query.forgetLists(notIn: [wines, books]))
        XCTAssertEqual(query.filters, [.lists([wines.id]), .favoritesOnly])
    }

    // MARK: Helpers

    private static func list(_ name: String) -> ListSummary {
        ListSummary(id: ListID(), details: ListDetails(name: name))
    }

    private func row(
        _ name: String,
        in list: ListSummary,
        rating: Double? = nil,
        addedAt: Date? = nil
    ) -> (recent: RecentEntry, list: ListSummary) {
        let entry = Entry(id: EntryID(), name: name, rating: rating, addedAt: addedAt, fieldValues: [:])
        return (RecentEntry(listID: list.id, entry: entry), list)
    }
}
