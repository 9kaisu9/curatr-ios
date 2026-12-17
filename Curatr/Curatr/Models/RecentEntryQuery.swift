import Foundation

/// What Recent Entries is narrowed to and ordered by (#300): filters, and sort factors in priority
/// order. Unlike a List's `EntryQuery` it spans every List the Account owns, so it offers nothing
/// that belongs to one Schema — no Field, no Place — only what every Entry has, which List it's in,
/// and when it was added or last changed.
///
/// The halves run in different places. Filters go to the server as `RecentEntryCriteria`, which
/// narrows before cutting down to the most recent few, so "only Wines" shows Wines' most recently
/// changed Entries rather than whichever of them made the Account-wide cut. Sorting runs on the
/// phone over what came back. Nothing applied means most recently changed first, the order they're
/// fetched in.
struct RecentEntryQuery: Equatable, Codable, Sendable {
    /// In priority order: each factor only orders Entries that tie on every factor above it, and
    /// most recently changed first settles whatever ties on all of them.
    var sorts: [RecentEntrySort] = []
    /// Every one must hold for an Entry to be shown.
    var filters: [RecentEntryFilter] = []

    /// `rows`, most recently changed first as fetched, ordered by `sorts`. An Entry without a value
    /// for a factor — no Rating, or no date added from an older backend — comes last, whichever way
    /// it runs.
    func sort(_ rows: [(recent: RecentEntry, list: ListSummary)]) -> [(recent: RecentEntry, list: ListSummary)] {
        prioritySorted(rows, by: sorts.map { sort in (read: sort.key.sortValue, ascending: sort.ascending) })
    }

    /// What the server narrows Recent Entries by, with "Today" and "Last 7 days" counted from `now`
    /// on `calendar`. A filter added but not yet set narrows nothing.
    func criteria(now: Date, calendar: Calendar) -> RecentEntryCriteria {
        var criteria = RecentEntryCriteria()
        for filter in filters {
            switch filter {
            case let .lists(listIDs):
                criteria.listIDs = listIDs.isEmpty ? nil : listIDs
            case .favoritesOnly:
                criteria.favoritesOnly = true
            case let .changedWithin(period):
                criteria.changedSince = period.start(before: now, calendar: calendar)
            case let .change(change):
                criteria.change = change
            case let .ratingRange(min, max):
                (criteria.ratingMin, criteria.ratingMax) = (min, max)
            }
        }
        return criteria
    }

    /// Drops from a Lists filter every List that isn't among `lists` any more — deleted since, or
    /// given away — so it never narrows Recent Entries to a List that can't show. Says whether
    /// anything was dropped.
    mutating func forgetLists(notIn lists: [ListSummary]) -> Bool {
        let known = Set(lists.map(\.id))
        var changed = false
        filters = filters.map { filter in
            guard case let .lists(listIDs) = filter, !listIDs.isSubset(of: known) else { return filter }
            changed = true
            return .lists(listIDs.intersection(known))
        }
        return changed
    }
}

/// What Recent Entries can be sorted by.
enum RecentEntrySortKey: String, Hashable, Codable, Sendable, CaseIterable {
    /// Read off the order Recent Entries are fetched in, most recently changed first.
    case lastChanged
    case dateAdded
    case name
    /// By the name of the List each Entry is in, which groups them by List.
    case list
    case rating

    fileprivate var sortValue: ((recent: RecentEntry, list: ListSummary), Int) -> SortValue? {
        switch self {
        case .lastChanged: { .number(-Double($1)) }
        case .dateAdded: { row, _ in row.recent.entry.addedAt.map { .number($0.timeIntervalSinceReferenceDate) } }
        case .name: { row, _ in .text(row.recent.entry.name) }
        case .list: { row, _ in .text(row.list.details.name) }
        case .rating: { row, _ in row.recent.entry.rating.map(SortValue.number) }
        }
    }
}

/// A key to sort Recent Entries by, and which way.
struct RecentEntrySort: Hashable, Codable, Sendable {
    var key: RecentEntrySortKey
    var ascending: Bool
}

/// What one `RecentEntryFilter` is a condition on. Recent Entries holds at most one filter per subject.
enum RecentEntryFilterSubject: String, Hashable, Sendable, CaseIterable {
    case lists
    case favorite
    case when
    case change
    case rating
}

/// One condition on a recent Entry, applied by the server before the most recent few are picked.
enum RecentEntryFilter: Hashable, Codable, Sendable {
    /// In any one of these Lists. None picked is a filter added but not yet set: it narrows nothing.
    case lists(Set<ListID>)
    case favoritesOnly
    /// Added or changed within this period.
    case changedWithin(RecentPeriod)
    /// Only Entries never changed since they were added, or only those that have been.
    case change(EntryChange)
    /// A Rating inside this range, either end optional, in a List with Ratings on. Neither end is a
    /// filter added but not yet set.
    case ratingRange(min: Double?, max: Double?)

    var subject: RecentEntryFilterSubject {
        switch self {
        case .lists: .lists
        case .favoritesOnly: .favorite
        case .changedWithin: .when
        case .change: .change
        case .ratingRange: .rating
        }
    }
}

/// How far back a When filter on Recent Entries reaches.
enum RecentPeriod: String, Hashable, Codable, Sendable, CaseIterable {
    /// Since the start of today, where the phone is.
    case today
    case lastSevenDays
    case lastThirtyDays

    fileprivate func start(before now: Date, calendar: Calendar) -> Date {
        switch self {
        case .today: calendar.startOfDay(for: now)
        case .lastSevenDays: calendar.date(byAdding: .day, value: -7, to: now) ?? now
        case .lastThirtyDays: calendar.date(byAdding: .day, value: -30, to: now) ?? now
        }
    }
}

/// Whether an Entry has been changed since it was added.
enum EntryChange: String, Hashable, Codable, Sendable, CaseIterable {
    case added
    case changed
}

/// What the server narrows Recent Entries by before picking the most recent few; every criterion
/// left at its default narrows nothing.
struct RecentEntryCriteria: Equatable, Sendable {
    var listIDs: Set<ListID>?
    var favoritesOnly = false
    var changedSince: Date?
    var change: EntryChange?
    var ratingMin: Double?
    var ratingMax: Double?
}
