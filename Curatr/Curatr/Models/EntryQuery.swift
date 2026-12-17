import CoreLocation
import Foundation

/// What a List's Entry list is narrowed to and ordered by: a search by Name (and Place name, on a
/// List that uses Places), any number of filters, and sort factors in priority order (#22). Pure,
/// and run entirely on-device over the Entries already fetched for the List, so every change is a
/// local, instant operation with no round trip. Where the phone is, for a sort by distance (#156),
/// is handed in when it's applied rather than read here, and never becomes part of the query.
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

    /// The area "Search this area" last narrowed the List to, whether or not it applies right now.
    var area: MapArea? {
        filters.lazy.compactMap { filter in
            if case let .area(area) = filter { area } else { nil }
        }.first
    }

    /// Narrows the List to `area` (#158), in place of any area it was narrowed to before: one area
    /// filter at most, never a stack of them.
    mutating func filter(to area: MapArea) {
        if let index = filters.firstIndex(where: { $0.subject == .area }) {
            filters[index] = .area(area)
        } else {
            filters.append(.area(area))
        }
    }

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
    /// direction it runs. A sort by distance measures from `phone`, and is skipped while there's no
    /// fix for it yet, or none to be had.
    func apply(to entries: [Entry], schema: SchemaDraft, phoneAt phone: CLLocationCoordinate2D? = nil) -> [Entry] {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let conditions = filters.compactMap { $0.condition(in: schema) }
        let kept = entries.filter { entry in
            (needle.isEmpty || Self.searchedText(of: entry, in: schema).contains { Self.matches($0, needle) })
                && conditions.allSatisfy { $0(entry) }
        }
        let factors = sorts.compactMap { sort in
            sort.key.sortValue(in: schema, phoneAt: phone).map { (read: $0, ascending: sort.ascending) }
        }
        return prioritySorted(kept, by: factors)
    }
}

/// `items` ordered by `factors` in priority order: each one only orders items tied on every factor
/// above it, those without a value for a factor come last whichever way it runs, and whatever ties
/// on all of them keeps its order in `items`. A factor reads its value off an item and the item's
/// place in `items`. Shared by a List's `EntryQuery` and Recent Entries' `RecentEntryQuery`.
func prioritySorted<Item>(_ items: [Item], by factors: [(read: (Item, Int) -> SortValue?, ascending: Bool)]) -> [Item] {
    guard !factors.isEmpty else { return items }
    return items
        .enumerated()
        .map { offset, item in (offset: offset, item: item, values: factors.map { $0.read(item, offset) }) }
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
        .map(\.item)
}

/// What an Entry list can be sorted by: when each Entry was added, its Name, its Rating, how far its
/// Place is from the phone, or one of the Schema's Fields.
enum EntrySortKey: Hashable, Codable, Sendable {
    /// Read off the order Entries are fetched in, newest first, since that order is what records it.
    case dateAdded
    case name
    case rating
    /// How far an Entry's Place is from where the phone is now, in a straight line (#156).
    case distance
    case field(FieldDraft.ID)

    /// How to read this key's value off an Entry under `schema`, or `nil` when the key can't sort
    /// this List — Ratings or Places switched off, a Field that's since been deleted or is a Type
    /// with no natural order (#22): Photo, and Multi-Select, which has no single leading Option — or,
    /// for distance, no `phone` to measure from. The value is read off an Entry and its place in the
    /// fetched, newest-first order.
    fileprivate func sortValue(in schema: SchemaDraft, phoneAt phone: CLLocationCoordinate2D?) -> ((Entry, Int) -> SortValue?)? {
        switch self {
        case .dateAdded:
            return { .number(-Double($1)) }
        case .name:
            return { entry, _ in .text(entry.name) }
        case .rating:
            guard schema.ratingEnabled else { return nil }
            return { entry, _ in entry.rating.map(SortValue.number) }
        case .distance:
            guard schema.placesEnabled, let phone else { return nil }
            let origin = CLLocation(latitude: phone.latitude, longitude: phone.longitude)
            return { entry, _ in
                entry.place(in: schema).map { .number(origin.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))) }
            }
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
    /// Distance is one whenever the List uses Places, whether or not there's a fix to measure from yet.
    static func available(in schema: SchemaDraft) -> [EntrySortKey] {
        let keys: [EntrySortKey] = [.dateAdded, .name, .rating, .distance] + schema.fields.map { .field($0.id) }
        return keys.filter { key in
            key == .distance ? schema.placesEnabled : key.sortValue(in: schema, phoneAt: nil) != nil
        }
    }
}

/// What one `EntryFilter` is a condition on: an Entry's Rating, its Place, whether it's a Favorite,
/// or its value for one Field.
enum EntryFilterSubject: Hashable, Sendable {
    case rating
    case area
    case favorite
    case field(FieldDraft.ID)
}

/// One condition on an Entry: a range on a Number, Date or Rating (inclusive, either end optional),
/// or equality on a Boolean, Single-Select or Multi-Select — where an Entry passes by holding any
/// one of the picked Options — or a Place inside an area of the map (#158), or being a Favorite
/// (#192). A range with neither end, or no Option picked, is a filter added but not yet set: it's
/// kept, so it stays on screen, but narrows nothing.
enum EntryFilter: Hashable, Codable, Sendable {
    case ratingRange(min: Double?, max: Double?)
    case numberRange(FieldDraft.ID, min: Double?, max: Double?)
    case dateRange(FieldDraft.ID, from: Date?, through: Date?)
    case boolean(FieldDraft.ID, Bool)
    case options(FieldDraft.ID, Set<FieldOptionDraft.ID>)
    /// Set from the map by "Search this area", never from the filter controls.
    case area(MapArea)
    /// Only the List's Favorites. Has no "not yet set" state, so adding it narrows straight away,
    /// and needs nothing of the Schema, so it applies to every List.
    case favoritesOnly

    /// What this filter is a condition on. A List holds at most one filter per subject.
    var subject: EntryFilterSubject {
        switch self {
        case .ratingRange: .rating
        case .area: .area
        case .favoritesOnly: .favorite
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
    /// it can't apply any more — Ratings or Places switched off, or its Field deleted since — or it's been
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
        case let .area(area):
            guard schema.placesEnabled else { return nil }
            return { $0.place(in: schema).map(area.contains) ?? false }
        case .favoritesOnly:
            return { $0.isFavorite }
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

/// One factor's value for an item, compared within its own kind.
enum SortValue {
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
