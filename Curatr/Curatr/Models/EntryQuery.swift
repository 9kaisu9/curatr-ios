import Foundation

/// What a List's Entry list is narrowed to and ordered by: a search by Name (and Place name, on a
/// List that uses Places), any number of filters, and sort factors in priority order (#22). Pure,
/// and run entirely on-device over the Entries already fetched for the List, so every change is a
/// local, instant operation with no round trip.
///
/// Nothing applied means newest first — the order the Entries are fetched in — uniformly, even on a
/// List that uses Ratings. A sort or filter that no longer fits the List (its Field deleted since,
/// or Ratings switched off) is skipped rather than emptying the list, since this state is
/// remembered across opens and the Schema can change in between.
struct EntryQuery: Equatable, Codable, Sendable {
    /// Matched against an Entry's Name and, while the List uses Places, its Place's name — never
    /// its address or any Field — ignoring case and accents.
    var search: String = ""
    /// In priority order: each factor only orders Entries that tie on every factor above it, and
    /// newest first settles whatever ties on all of them. Empty is newest first.
    var sorts: [EntrySort] = []
    /// Every one must hold for an Entry to be shown.
    var filters: [EntryFilter] = []

    /// What the search field says it searches, under `schema`.
    static func searchPrompt(for schema: SchemaDraft) -> String {
        schema.placesEnabled ? "Search by Name or Place" : "Search by Name"
    }

    /// The text of `entry` a search looks at: its Name, and its Place's name while the List uses
    /// Places — a Place kept from before they were switched off stays hidden, here too.
    private static func searchedText(of entry: Entry, in schema: SchemaDraft) -> [String] {
        [entry.name, entry.place(in: schema)?.name].compactMap { $0 }
    }

    /// Whether `text` holds `needle`, ignoring case and accents.
    private static func matches(_ text: String, _ needle: String) -> Bool {
        text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// `entries` — newest first, as fetched — searched, filtered and sorted. Among Entries that tie on
    /// every factor above it, those without a value for a factor always come last, whichever
    /// direction it runs.
    func apply(to entries: [Entry], schema: SchemaDraft) -> [Entry] {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let conditions = filters.compactMap { $0.condition(in: schema) }
        let kept = entries.filter { entry in
            (needle.isEmpty || Self.searchedText(of: entry, in: schema).contains { Self.matches($0, needle) })
                && conditions.allSatisfy { $0(entry) }
        }
        let factors = sorts.compactMap { sort in
            sort.key.sortValue(in: schema).map { (read: $0, ascending: sort.ascending) }
        }
        guard !factors.isEmpty else { return kept }
        return kept
            .enumerated()
            .map { offset, entry in (offset: offset, entry: entry, values: factors.map { $0.read(entry, offset) }) }
            .sorted { lhs, rhs in
                for (index, factor) in factors.enumerated() {
                    switch (lhs.values[index], rhs.values[index]) {
                    case let (lhsValue?, rhsValue?):
                        let order = lhsValue.compare(rhsValue)
                        if order != .orderedSame {
                            return order == (factor.ascending ? .orderedAscending : .orderedDescending)
                        }
                    case (.some, nil): return true
                    case (nil, .some): return false
                    case (nil, nil): break
                    }
                }
                return lhs.offset < rhs.offset
            }
            .map(\.entry)
    }
}

/// What an Entry list can be sorted by: when each Entry was added, its Name, its Rating, or one of
/// the Schema's Fields.
enum EntrySortKey: Hashable, Codable, Sendable {
    /// Read off the order Entries are fetched in, newest first, since that order is what records it.
    case dateAdded
    case name
    case rating
    case field(FieldDraft.ID)

    /// How to read this key's value off an Entry under `schema`, or `nil` when the key can't sort
    /// this List at all — Ratings switched off, or a Field that's since been deleted or is a Type
    /// with no natural order (#22): Photo, and Multi-Select, which has no single leading Option.
    /// The value is read off an Entry and its place in the fetched, newest-first order.
    fileprivate func sortValue(in schema: SchemaDraft) -> ((Entry, Int) -> SortValue?)? {
        switch self {
        case .dateAdded:
            return { .number(-Double($1)) }
        case .name:
            return { entry, _ in .text(entry.name) }
        case .rating:
            guard schema.ratingEnabled else { return nil }
            return { entry, _ in entry.rating.map(SortValue.number) }
        case let .field(fieldID):
            guard let field = schema.field(fieldID) else { return nil }
            switch field.type {
            case .text:
                return { entry, _ in entry.fieldValues[fieldID]?.text.map(SortValue.text) }
            case .number:
                return { entry, _ in entry.fieldValues[fieldID]?.number.map(SortValue.number) }
            case .date:
                return { entry, _ in entry.fieldValues[fieldID]?.date.map { .number($0.timeIntervalSinceReferenceDate) } }
            case .boolean:
                return { entry, _ in entry.fieldValues[fieldID]?.boolean.map { .number($0 ? 1 : 0) } }
            case .singleSelect:
                // By the Option's place in the Field, retired ones included, so an Entry still
                // holding a retired Option sorts where that Option always stood.
                let positions = Dictionary(uniqueKeysWithValues: field.options.enumerated().map { ($0.element.id, $0.offset) })
                return { entry, _ in
                    entry.fieldValues[fieldID]?.singleSelectID.flatMap { positions[$0] }.map { .number(Double($0)) }
                }
            case .multiSelect, .photo:
                return nil
            }
        }
    }

    /// Every key that can sort a List under `schema`, in the order a sort control offers them.
    static func available(in schema: SchemaDraft) -> [EntrySortKey] {
        ([.dateAdded, .name, .rating] + schema.fields.map { .field($0.id) }).filter { $0.sortValue(in: schema) != nil }
    }
}

/// What one `EntryFilter` is a condition on: an Entry's Rating, or its value for one Field.
enum EntryFilterSubject: Hashable, Sendable {
    case rating
    case field(FieldDraft.ID)
}

/// One condition on an Entry: a range on a Number, Date or Rating (inclusive, either end optional),
/// or equality on a Boolean, Single-Select or Multi-Select — where an Entry passes by holding any
/// one of the picked Options. A range with neither end, or no Option picked, is a filter added but
/// not yet set: it's kept, so it stays on screen, but narrows nothing.
enum EntryFilter: Hashable, Codable, Sendable {
    case ratingRange(min: Double?, max: Double?)
    case numberRange(FieldDraft.ID, min: Double?, max: Double?)
    case dateRange(FieldDraft.ID, from: Date?, through: Date?)
    case boolean(FieldDraft.ID, Bool)
    case options(FieldDraft.ID, Set<FieldOptionDraft.ID>)

    /// What this filter is a condition on. A List holds at most one filter per subject.
    var subject: EntryFilterSubject {
        switch self {
        case .ratingRange: .rating
        case let .numberRange(fieldID, _, _), let .dateRange(fieldID, _, _), let .boolean(fieldID, _), let .options(fieldID, _):
            .field(fieldID)
        }
    }

    /// The Options a filter on `field` offers to pick from: every live one, plus any retired one
    /// that an Entry in `entries` still holds — a retired Option nothing holds could only ever
    /// filter the List down to nothing. In the Field's own Option order.
    static func offeredOptions(for field: FieldDraft, in entries: [Entry]) -> [FieldOptionDraft] {
        let held = Set(entries.flatMap { entry -> [FieldOptionDraft.ID] in
            switch entry.fieldValues[field.id] {
            case let .singleSelect(optionID): [optionID]
            case let .multiSelect(optionIDs): optionIDs
            default: []
            }
        })
        return field.options.filter { !$0.retired || held.contains($0.id) }
    }

    /// Whether this filter still narrows a List under `schema`, rather than being skipped.
    func applies(to schema: SchemaDraft) -> Bool {
        condition(in: schema) != nil
    }

    /// Whether an Entry passes this filter under `schema`, or `nil` when it doesn't narrow the List:
    /// it can't apply any more — Ratings switched off, or its Field deleted since — or it's been
    /// added but not yet set, a range with neither end or no Option picked. An Entry with no value
    /// for what's being filtered never passes a filter that is set.
    fileprivate func condition(in schema: SchemaDraft) -> ((Entry) -> Bool)? {
        switch self {
        case .ratingRange(nil, nil), .numberRange(_, nil, nil), .dateRange(_, nil, nil):
            return nil
        case let .options(_, picked) where picked.isEmpty:
            return nil
        case let .ratingRange(min, max):
            guard schema.ratingEnabled else { return nil }
            return { $0.rating.map { Self.contains($0, min: min, max: max) } ?? false }
        case let .numberRange(fieldID, min, max):
            guard Self.field(fieldID, in: schema, is: [.number]) else { return nil }
            return { $0.fieldValues[fieldID]?.number.map { Self.contains($0, min: min, max: max) } ?? false }
        case let .dateRange(fieldID, from, through):
            guard Self.field(fieldID, in: schema, is: [.date]) else { return nil }
            return { $0.fieldValues[fieldID]?.date.map { Self.contains($0, min: from, max: through) } ?? false }
        case let .boolean(fieldID, answer):
            guard Self.field(fieldID, in: schema, is: [.boolean]) else { return nil }
            return { $0.fieldValues[fieldID]?.boolean == answer }
        case let .options(fieldID, picked):
            guard Self.field(fieldID, in: schema, is: [.singleSelect, .multiSelect]) else { return nil }
            return { entry in
                switch entry.fieldValues[fieldID] {
                case let .singleSelect(optionID): picked.contains(optionID)
                case let .multiSelect(optionIDs): !picked.isDisjoint(with: optionIDs)
                default: false
                }
            }
        }
    }

    private static func field(_ fieldID: FieldDraft.ID, in schema: SchemaDraft, is types: Set<FieldType>) -> Bool {
        schema.field(fieldID).map { types.contains($0.type) } ?? false
    }

    private static func contains<Value: Comparable>(_ value: Value, min: Value?, max: Value?) -> Bool {
        (min.map { value >= $0 } ?? true) && (max.map { value <= $0 } ?? true)
    }
}

/// A key to sort a List's Entries by, and which way.
struct EntrySort: Hashable, Codable, Sendable {
    var key: EntrySortKey
    var ascending: Bool
}

private enum SortValue {
    case text(String)
    case number(Double)

    func compare(_ other: SortValue) -> ComparisonResult {
        switch (self, other) {
        case let (.text(lhs), .text(rhs)): lhs.localizedStandardCompare(rhs)
        case let (.number(lhs), .number(rhs)): lhs < rhs ? .orderedAscending : lhs > rhs ? .orderedDescending : .orderedSame
        default: .orderedSame
        }
    }
}
