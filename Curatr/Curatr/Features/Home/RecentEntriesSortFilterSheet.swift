import SwiftUI

/// The sheet behind Recent Entries' Sort & Filter button (#300): a List's sheet in look and
/// behaviour (`SortFilterSheetFrame`), with what fits Entries from every List rather than one
/// Schema's Fields. Edits go to a draft and only reach Recent Entries on Apply.
///
/// **Sort** is a priority list of factors — Last changed, Date added, Name, List and Rating — each
/// with its own direction, reordered by dragging and removed with × or Clear All; most recently
/// changed first settles whatever's left.
///
/// **Filter** adds one filter at a time — Lists, Favorites, When, Added or changed, and Rating —
/// each removed with ×. Every filter set must hold; a Lists filter with none picked or a Rating
/// range with neither end narrows nothing.
struct RecentEntriesSortFilterSheet: View {
    /// The Account's own Lists, which a Lists filter picks from — the ones Recent Entries covers.
    let lists: [ListSummary]
    /// Handed the draft on Apply. Never called on Cancel.
    let onApply: (RecentEntryQuery) -> Void
    @State private var query: RecentEntryQuery

    init(query: RecentEntryQuery, lists: [ListSummary], onApply: @escaping (RecentEntryQuery) -> Void) {
        self.lists = lists
        self.onApply = onApply
        _query = State(initialValue: query)
    }

    var body: some View {
        SortFilterSheetFrame(onApply: { onApply(query) }) {
            sortSection
        } filter: {
            filterSection
        }
    }

    // MARK: Sort

    @ViewBuilder
    private var sortSection: some View {
        ForEach(query.sorts, id: \.key) { sort in
            SortFactorRow(
                label: sort.key.label,
                ascending: sort.ascending,
                directionLabel: sort.key.directionLabel(ascending: sort.ascending),
                onToggleDirection: { toggleDirection(of: sort.key) },
                onRemove: { query.sorts.removeAll { $0.key == sort.key } }
            )
            .sortFilterListRow()
        }
        .onMove { query.sorts.move(fromOffsets: $0, toOffset: $1) }

        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            HStack(spacing: CuratrSpacing.small) {
                let unusedKeys = RecentEntrySortKey.allCases.filter { key in !query.sorts.contains { $0.key == key } }
                if !unusedKeys.isEmpty {
                    CuratrMenu(items: unusedKeys.map { key in
                        CuratrMenuItem(key.label) {
                            query.sorts.append(RecentEntrySort(key: key, ascending: key.ascendsByDefault))
                        }
                    }) {
                        SortFilterAddMenuLabel(title: query.sorts.isEmpty ? "+ Sort By" : "+ Then By")
                    }
                }
                Spacer(minLength: 0)
                if !query.sorts.isEmpty {
                    CuratrPillButton(title: "Clear All", filled: false) { query.sorts = [] }
                }
            }
            // Once Last changed is a factor it settles every tie itself, so the fallback never shows.
            if !query.sorts.contains(where: { $0.key == .lastChanged }) {
                Text(query.sorts.isEmpty ? "Most recently changed first" : "Then most recently changed first")
                    .curatrText(.caption)
            }
        }
        .sortFilterListRow()
    }

    private func toggleDirection(of key: RecentEntrySortKey) {
        guard let index = query.sorts.firstIndex(where: { $0.key == key }) else { return }
        query.sorts[index].ascending.toggle()
    }

    // MARK: Filter

    @ViewBuilder
    private var filterSection: some View {
        ForEach(query.filters, id: \.subject) { filter in
            FilterCard(title: filter.subject.label, onRemove: { setFilter(nil, for: filter.subject) }) {
                control(for: filter)
            }
            .sortFilterListRow()
        }

        let unusedSubjects = RecentEntryFilterSubject.allCases.filter { subject in !query.filters.contains { $0.subject == subject } }
        HStack(spacing: CuratrSpacing.small) {
            if !unusedSubjects.isEmpty {
                CuratrMenu(items: unusedSubjects.map { subject in
                    CuratrMenuItem(subject.label) { setFilter(subject.newFilter, for: subject) }
                }) {
                    SortFilterAddMenuLabel(title: "+ Add Filter")
                }
            }
            Spacer(minLength: 0)
            if !query.filters.isEmpty {
                CuratrPillButton(title: "Clear All", filled: false) { query.filters = [] }
            }
        }
        .sortFilterListRow()
    }

    @ViewBuilder
    private func control(for filter: RecentEntryFilter) -> some View {
        switch filter {
        case let .lists(picked):
            pills(lists, title: \.details.name, isSelected: { picked.contains($0.id) }) { list in
                var updated = picked
                if updated.remove(list.id) == nil { updated.insert(list.id) }
                setFilter(.lists(updated), for: .lists)
            }
        case .favoritesOnly:
            Text("Only the Entries marked as Favorites.")
                .curatrText(.caption)
        case let .changedWithin(period):
            pills(RecentPeriod.allCases, title: \.label, isSelected: { $0 == period }) {
                setFilter(.changedWithin($0), for: .when)
            }
        case let .change(change):
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                pills(EntryChange.allCases, title: \.label, isSelected: { $0 == change }) {
                    setFilter(.change($0), for: .change)
                }
                Text(change == .added ? "Entries not changed since they were added." : "Entries changed since they were added.")
                    .curatrText(.caption)
            }
        case let .ratingRange(min, max):
            HStack(spacing: CuratrSpacing.small) {
                BoundedDecimalField(
                    value: Binding(get: { min }, set: { setFilter(.ratingRange(min: $0, max: max), for: .rating) }),
                    lowerBound: 0, upperBound: 10, fractionLength: 1
                )
                Text("to")
                    .curatrText(.secondary)
                BoundedDecimalField(
                    value: Binding(get: { max }, set: { setFilter(.ratingRange(min: min, max: $0), for: .rating) }),
                    lowerBound: 0, upperBound: 10, fractionLength: 1
                )
            }
        }
    }

    private func pills<Item: Hashable>(
        _ items: [Item],
        title: KeyPath<Item, String>,
        isSelected: @escaping (Item) -> Bool,
        action: @escaping (Item) -> Void
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(items, id: \.self) { item in
                    SortFilterPill(title: item[keyPath: title], isSelected: isSelected(item)) { action(item) }
                }
            }
        }
    }

    private func setFilter(_ filter: RecentEntryFilter?, for subject: RecentEntryFilterSubject) {
        if let index = query.filters.firstIndex(where: { $0.subject == subject }) {
            if let filter {
                query.filters[index] = filter
            } else {
                query.filters.remove(at: index)
            }
        } else if let filter {
            query.filters.append(filter)
        }
    }
}

private extension RecentEntrySortKey {
    var label: String {
        switch self {
        case .lastChanged: "Last changed"
        case .dateAdded: "Date added"
        case .name: "Name"
        case .list: "List"
        case .rating: "Rating"
        }
    }

    /// Which way a sort first runs once this key is picked: A to Z, newest or best rated first.
    var ascendsByDefault: Bool {
        switch self {
        case .name, .list: true
        case .lastChanged, .dateAdded, .rating: false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .lastChanged, .dateAdded: ascending ? "Oldest first" : "Newest first"
        case .name, .list: ascending ? "A to Z" : "Z to A"
        case .rating: ascending ? "Lowest first" : "Highest first"
        }
    }
}

private extension RecentEntryFilterSubject {
    var label: String {
        switch self {
        case .lists: "Lists"
        case .favorite: "Favorites"
        case .when: "When"
        case .change: "Added or changed"
        case .rating: "Rating"
        }
    }

    /// A newly added filter: Lists and Rating start unset and narrow nothing until they're given a
    /// List or a range; When and Added or changed have no unset answer, so start on the last 7
    /// days and on Added; Favorites has nothing to set.
    var newFilter: RecentEntryFilter {
        switch self {
        case .lists: .lists([])
        case .favorite: .favoritesOnly
        case .when: .changedWithin(.lastSevenDays)
        case .change: .change(.added)
        case .rating: .ratingRange(min: nil, max: nil)
        }
    }
}

private extension RecentPeriod {
    var label: String {
        switch self {
        case .today: "Today"
        case .lastSevenDays: "Last 7 days"
        case .lastThirtyDays: "Last 30 days"
        }
    }
}

private extension EntryChange {
    var label: String {
        switch self {
        case .added: "Added"
        case .changed: "Changed"
        }
    }
}
