import Foundation
import Supabase

/// The real `EntryRepository`: `save_entry` (a single Postgres RPC, see its migration) inserts the
/// `entry` row and every `field_value` row for a typed Entry in one transaction, so a partial write
/// can never occur — per ADR-0001 and #65. Loading, editing and deleting are RPCs too
/// (`load_entries`, `update_entry`, `delete_entry`, see their migration), for the same reason: each
/// spans `entry` and `field_value` at once. Requires an `AccountSession` to construct;
/// `accountSession.accessToken` authenticates every request this repository makes, independent of
/// `SupabaseConfig.client`'s own live session, so a repository can be built directly from any
/// `AccountSession` — in an integration test, against a disposable Supabase project, with no
/// `AuthSessionStore` or real Sign in with Apple involved.
actor SupabaseEntryRepository: EntryRepository {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID {
        let params = SaveEntryParams(
            entryID: entry.id,
            listID: listID.rawValue,
            name: entry.trimmedName,
            rating: entry.rating,
            fieldValues: Self.fieldValueParams(from: entry),
            photos: Self.photoParams(from: entry),
            place: entry.place,
            isFavorite: entry.isFavorite
        )
        do {
            try await client.rpc("save_entry", params: params).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .saveFailed)
        }
        return EntryID(rawValue: entry.id)
    }

    func load(listID: ListID) async throws -> [Entry] {
        let loaded: [LoadedEntry]
        do {
            loaded = try await client
                .rpc("load_entries", params: LoadEntriesParams(listID: listID.rawValue))
                .execute()
                .value
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .loadFailed)
        }
        return loaded.map(\.entry)
    }

    func loadRecent(limit: Int, criteria: RecentEntryCriteria) async throws -> [RecentEntry] {
        let loaded: [LoadedRecentEntry]
        do {
            loaded = try await client
                .rpc("load_recent_entries", params: LoadRecentEntriesParams(limit: limit, criteria: criteria))
                .execute()
                .value
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .loadFailed)
        }
        return loaded.map(\.recentEntry)
    }

    func update(entry: EntryDraft) async throws {
        do {
            try await client.rpc("update_entry", params: UpdateEntryParams(entry: entry)).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func setFavorite(entryID: EntryID, isFavorite: Bool) async throws {
        do {
            try await client
                .rpc("set_entry_favorite", params: SetEntryFavoriteParams(entryID: entryID.rawValue, isFavorite: isFavorite))
                .execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func delete(entryID: EntryID) async throws {
        do {
            try await client.rpc("delete_entry", params: DeleteEntryParams(entryID: entryID.rawValue)).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .deleteFailed)
        }
    }

    func spreadsheetImportRoom(listID: ListID) async throws -> Int {
        do {
            return try await client
                .rpc("spreadsheet_import_room", params: SpreadsheetImportRoomParams(listID: listID.rawValue))
                .execute()
                .value
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func importEntries(_ drafts: [EntryDraft], to listID: ListID) async throws -> [EntryID] {
        let params = ImportEntriesParams(listID: listID.rawValue, entries: drafts.map(ImportedEntryParam.init))
        do {
            try await client.rpc("import_entries", params: params).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .saveFailed)
        }
        return drafts.map { EntryID(rawValue: $0.id) }
    }

    func undoImport(_ entryIDs: [EntryID], from listID: ListID) async throws {
        let params = UndoImportParams(listID: listID.rawValue, entryIDs: entryIDs.map(\.rawValue))
        do {
            try await client.rpc("undo_spreadsheet_import", params: params).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .deleteFailed)
        }
    }

    /// One `FieldValueParam` per single-valued Field the Entry holds a value for, or one per
    /// selected Option for a Multi-Select. `.photo` is left out: Photos aren't values (ADR-0001),
    /// and travel separately, as `photoParams(from:)`.
    static func fieldValueParams(from entry: EntryDraft) -> [FieldValueParam] {
        entry.fieldValues.flatMap { draft -> [FieldValueParam] in
            guard let value = draft.value else { return [] }
            switch value {
            case let .text(text):
                return [FieldValueParam(fieldID: draft.fieldID, textValue: text)]
            case let .number(number):
                return [FieldValueParam(fieldID: draft.fieldID, numberValue: number)]
            case let .date(date):
                return [FieldValueParam(fieldID: draft.fieldID, dateValue: dateOnlyFormatter.string(from: date))]
            case let .boolean(boolean):
                return [FieldValueParam(fieldID: draft.fieldID, booleanValue: boolean)]
            case let .singleSelect(optionID):
                return [FieldValueParam(fieldID: draft.fieldID, fieldOptionID: optionID)]
            case let .multiSelect(optionIDs):
                return optionIDs.map { FieldValueParam(fieldID: draft.fieldID, fieldOptionID: $0) }
            case .photo:
                return []
            }
        }
    }

    /// One `photo` row per Photo the Entry holds: its Main Photo (no Field), then each Photo Field's,
    /// positioned within that Field in the order the Entry holds them.
    static func photoParams(from entry: EntryDraft) -> [PhotoParam] {
        let mainPhoto = entry.mainPhoto.map { [PhotoParam(id: $0.rawValue, fieldID: nil, position: 0)] } ?? []
        return mainPhoto + entry.fieldValues.flatMap { draft -> [PhotoParam] in
            (draft.value?.photoIDs ?? []).enumerated().map { position, photoID in
                PhotoParam(id: photoID.rawValue, fieldID: draft.fieldID, position: position)
            }
        }
    }

    /// `field_value.date_value`'s `yyyy-MM-dd` both ways, at UTC midnight — the one place the
    /// date-only format is spelled, so a value written and then read back is the same `Date`.
    static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

/// `save_entry`'s parameters, encoded as its Postgres argument names — `PostgrestClient`'s default
/// encoder uses each property's own key, not `snake_case` conversion, so these `CodingKeys` are
/// load-bearing.
///
/// `encode(to:)` is written out rather than synthesized for the sake of `rating`: the synthesized
/// one uses `encodeIfPresent` for an optional, so an Entry with no Rating sent no `p_rating` key at
/// all — and PostgREST resolves an RPC by the argument names it was given, so the call failed to
/// find `save_entry` rather than pass it a null. Every Entry in a List with Rating switched off,
/// and every optional Rating left blank, hit that. `place` is always sent too, null for none.
struct SaveEntryParams: Encodable, Sendable {
    let entryID: UUID
    let listID: UUID
    let name: String
    let rating: Double?
    let fieldValues: [FieldValueParam]
    let photos: [PhotoParam]
    let place: Place?
    let isFavorite: Bool

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
        case listID = "p_list_id"
        case name = "p_name"
        case rating = "p_rating"
        case fieldValues = "p_field_values"
        case photos = "p_photos"
        case place = "p_place"
        case isFavorite = "p_favorite"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entryID, forKey: .entryID)
        try container.encode(listID, forKey: .listID)
        try container.encode(name, forKey: .name)
        try container.encode(rating, forKey: .rating)
        try container.encode(fieldValues, forKey: .fieldValues)
        try container.encode(photos, forKey: .photos)
        try container.encode(place, forKey: .place)
        try container.encode(isFavorite, forKey: .isFavorite)
    }
}

/// One `field_value` row-to-be, matching `jsonb_array_elements`' expected shape in `save_entry`.
struct FieldValueParam: Encodable, Sendable, Equatable {
    let fieldID: UUID
    let fieldOptionID: UUID?
    let textValue: String?
    let numberValue: Double?
    let dateValue: String?
    let booleanValue: Bool?

    init(
        fieldID: UUID,
        fieldOptionID: UUID? = nil,
        textValue: String? = nil,
        numberValue: Double? = nil,
        dateValue: String? = nil,
        booleanValue: Bool? = nil
    ) {
        self.fieldID = fieldID
        self.fieldOptionID = fieldOptionID
        self.textValue = textValue
        self.numberValue = numberValue
        self.dateValue = dateValue
        self.booleanValue = booleanValue
    }

    enum CodingKeys: String, CodingKey {
        case fieldID = "field_id"
        case fieldOptionID = "field_option_id"
        case textValue = "text_value"
        case numberValue = "number_value"
        case dateValue = "date_value"
        case booleanValue = "boolean_value"
    }
}

/// One `photo` row-to-be, matching what `save_entry`/`update_entry` read from `p_photos`. A Main
/// Photo's `fieldID` is encoded as an explicit null, not left out.
struct PhotoParam: Encodable, Sendable, Equatable {
    let id: UUID
    let fieldID: UUID?
    let position: Int

    enum CodingKeys: String, CodingKey {
        case id
        case fieldID = "field_id"
        case position
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(fieldID, forKey: .fieldID)
        try container.encode(position, forKey: .position)
    }
}

/// `update_entry`'s parameters. `fieldIDs` is every Field the draft carries — the Fields the edit
/// covers, including ones left empty, whose stored values the backend clears — while `fieldValues`
/// is only the values it holds, shaped exactly as `save_entry`'s. `photos` is every Photo the draft
/// holds, Main Photo included: one stored for a covered Field (or as Main Photo) that it no longer
/// names is removed, and its bytes with it. `encode(to:)` is written out for the same `p_rating`
/// reason as `SaveEntryParams`.
///
/// `place` says what the edit does to the Place: null leaves it as stored — a draft that doesn't
/// cover it (Places were off when it was laid out) never showed it — an empty object clears it,
/// and a Place replaces it whole. `isFavorite` is always sent: a draft always speaks for the mark,
/// having started from the one stored.
struct UpdateEntryParams: Encodable, Sendable {
    let entryID: UUID
    let name: String
    let rating: Double?
    let fieldIDs: [UUID]
    let fieldValues: [FieldValueParam]
    let photos: [PhotoParam]
    let place: PlaceUpdate?
    let isFavorite: Bool

    /// What an edit sends as `p_place` when it covers the Place.
    enum PlaceUpdate: Encodable, Sendable, Equatable {
        case set(Place)
        case clear

        func encode(to encoder: Encoder) throws {
            switch self {
            case let .set(place):
                try place.encode(to: encoder)
            case .clear:
                // An empty object: any key type would do, since none is written.
                _ = encoder.container(keyedBy: CodingKeys.self)
            }
        }
    }

    init(entry: EntryDraft) {
        entryID = entry.id
        name = entry.trimmedName
        rating = entry.rating
        fieldIDs = entry.fieldValues.map(\.fieldID)
        fieldValues = SupabaseEntryRepository.fieldValueParams(from: entry)
        photos = SupabaseEntryRepository.photoParams(from: entry)
        place = entry.coversPlace ? entry.place.map(PlaceUpdate.set) ?? .clear : nil
        isFavorite = entry.isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
        case name = "p_name"
        case rating = "p_rating"
        case fieldIDs = "p_field_ids"
        case fieldValues = "p_field_values"
        case photos = "p_photos"
        case place = "p_place"
        case isFavorite = "p_favorite"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entryID, forKey: .entryID)
        try container.encode(name, forKey: .name)
        try container.encode(rating, forKey: .rating)
        try container.encode(fieldIDs, forKey: .fieldIDs)
        try container.encode(fieldValues, forKey: .fieldValues)
        try container.encode(photos, forKey: .photos)
        try container.encode(place, forKey: .place)
        try container.encode(isFavorite, forKey: .isFavorite)
    }
}

/// `import_entries`' parameters: the List, and every Entry the file adds.
struct ImportEntriesParams: Encodable, Sendable {
    let listID: UUID
    let entries: [ImportedEntryParam]

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case entries = "p_entries"
    }
}

/// One Entry `import_entries` saves, keyed by `save_entry`'s argument names without `p_`. No Photos:
/// a CSV has none. `rating` and `place` are written as explicit nulls, as `SaveEntryParams` writes them.
struct ImportedEntryParam: Encodable, Sendable {
    let entryID: UUID
    let name: String
    let rating: Double?
    let fieldValues: [FieldValueParam]
    let place: Place?
    let isFavorite: Bool

    init(draft: EntryDraft) {
        entryID = draft.id
        name = draft.trimmedName
        rating = draft.rating
        fieldValues = SupabaseEntryRepository.fieldValueParams(from: draft)
        place = draft.place
        isFavorite = draft.isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case entryID = "entry_id"
        case name
        case rating
        case fieldValues = "field_values"
        case place
        case isFavorite = "favorite"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entryID, forKey: .entryID)
        try container.encode(name, forKey: .name)
        try container.encode(rating, forKey: .rating)
        try container.encode(fieldValues, forKey: .fieldValues)
        try container.encode(place, forKey: .place)
        try container.encode(isFavorite, forKey: .isFavorite)
    }
}

struct SpreadsheetImportRoomParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

struct UndoImportParams: Encodable, Sendable {
    let listID: UUID
    let entryIDs: [UUID]

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case entryIDs = "p_entry_ids"
    }
}

/// `set_entry_favorite`'s parameters: the Entry, and the mark — nothing else, since the toggle
/// changes nothing else.
struct SetEntryFavoriteParams: Encodable, Sendable {
    let entryID: UUID
    let isFavorite: Bool

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
        case isFavorite = "p_favorite"
    }
}

struct LoadEntriesParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

/// `load_recent_entries`' parameters: the limit, and each criterion that narrows. One that doesn't is
/// left out, so the function's own default — narrowing nothing — applies, and a call that narrows
/// nothing sends only the limit, which a backend from before #300 still answers.
struct LoadRecentEntriesParams: Encodable, Sendable {
    let limit: Int
    let listIDs: [UUID]?
    /// `true`, or left out.
    let favoritesOnly: Bool?
    /// ISO 8601, as Postgres reads a `timestamptz`.
    let changedSince: String?
    let change: String?
    let ratingMin: Double?
    let ratingMax: Double?

    init(limit: Int, criteria: RecentEntryCriteria) {
        self.limit = limit
        listIDs = criteria.listIDs.map { $0.map(\.rawValue).sorted { $0.uuidString < $1.uuidString } }
        favoritesOnly = criteria.favoritesOnly ? true : nil
        changedSince = criteria.changedSince.map { ISO8601DateFormatter().string(from: $0) }
        change = criteria.change?.rawValue
        ratingMin = criteria.ratingMin
        ratingMax = criteria.ratingMax
    }

    enum CodingKeys: String, CodingKey {
        case limit = "p_limit"
        case listIDs = "p_list_ids"
        case favoritesOnly = "p_favorites_only"
        case changedSince = "p_changed_since"
        case change = "p_change"
        case ratingMin = "p_rating_min"
        case ratingMax = "p_rating_max"
    }
}

struct DeleteEntryParams: Encodable, Sendable {
    let entryID: UUID

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
    }
}

/// One Entry as `load_entries` returns it, and how it becomes an `Entry`.
struct LoadedEntry: Decodable, Sendable {
    let id: UUID
    let name: String
    let rating: Double?
    let values: [LoadedFieldValue]
    /// Absent from a response by a backend predating Photo, and read then as none.
    let photos: [LoadedPhoto]?
    /// Null while the List has Places off, and absent from a backend predating Place.
    let place: Place?
    /// Absent from a backend predating Favorites, and read then as not one.
    let favorite: Bool?
    /// Absent from a backend predating the Entry hold, and read then as not held.
    let held: Bool?
    /// When the Entry was added: only `load_entries`, only for the List's owner (#250).
    let addedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, rating, values, photos, place, favorite, held
        case addedAt = "added_at"
    }

    /// Each value row is read through its Field's *current* Type, which `load_entries` labels it
    /// with — so a Single-Select widened to Multi-Select reads back as Multi-Select with nothing
    /// rewritten (ADR-0002). A row of a Type this build doesn't know, or one missing the column its
    /// Type reads, is dropped rather than failing the whole List. Photos arrive apart from the
    /// values, already in order: the Main Photo first, then each Field's.
    var entry: Entry {
        var fieldValues: [FieldDraft.ID: FieldValue] = [:]
        for row in values {
            switch FieldType(postgresValue: row.type) {
            case .text:
                fieldValues[row.fieldID] = row.textValue.map(FieldValue.text)
            case .number:
                fieldValues[row.fieldID] = row.numberValue.map(FieldValue.number)
            case .date:
                fieldValues[row.fieldID] = row.dateValue
                    .flatMap(SupabaseEntryRepository.dateOnlyFormatter.date(from:))
                    .map(FieldValue.date)
            case .boolean:
                fieldValues[row.fieldID] = row.booleanValue.map(FieldValue.boolean)
            case .singleSelect:
                // ADR-0001: nothing in the database stops a Single-Select holding two rows, so the
                // first (by Option position) is the one shown.
                if fieldValues[row.fieldID] == nil {
                    fieldValues[row.fieldID] = row.fieldOptionID.map(FieldValue.singleSelect)
                }
            case .multiSelect:
                guard let optionID = row.fieldOptionID else { continue }
                fieldValues[row.fieldID] = .multiSelect((fieldValues[row.fieldID]?.multiSelectIDs ?? []) + [optionID])
            case .photo, nil:
                continue
            }
        }
        var mainPhoto: PhotoID?
        for photo in photos ?? [] {
            let photoID = PhotoID(rawValue: photo.id)
            if let fieldID = photo.fieldID {
                fieldValues[fieldID] = .photo((fieldValues[fieldID]?.photoIDs ?? []) + [photoID])
            } else {
                mainPhoto = photoID
            }
        }
        var entry = Entry(
            id: EntryID(rawValue: id),
            name: name,
            rating: rating,
            mainPhoto: mainPhoto,
            place: place,
            isFavorite: favorite ?? false,
            fieldValues: fieldValues
        )
        entry.isHeld = held ?? false
        entry.addedAt = addedAt.flatMap(Self.timestamp)
        return entry
    }
}

extension LoadedEntry {
    /// A Postgres `timestamptz` as `jsonb` writes it — `2026-11-19T20:40:24.123456+00:00` — to the
    /// second: its microseconds dropped, since the formatter reads no more than milliseconds.
    static func timestamp(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text.replacing(/\.\d+/, with: ""))
    }
}

/// One of `load_recent_entries`' results: the List it is in, and the Entry in exactly the shape
/// `load_entries` returns one.
struct LoadedRecentEntry: Decodable, Sendable {
    let listID: UUID
    let entry: LoadedEntry

    enum CodingKeys: String, CodingKey {
        case listID = "list_id"
        case entry
    }

    var recentEntry: RecentEntry {
        RecentEntry(listID: ListID(rawValue: listID), entry: entry.entry)
    }
}

struct LoadedFieldValue: Decodable, Sendable {
    let fieldID: UUID
    let type: String
    let fieldOptionID: UUID?
    let textValue: String?
    let numberValue: Double?
    let dateValue: String?
    let booleanValue: Bool?

    enum CodingKeys: String, CodingKey {
        case fieldID = "field_id"
        case type
        case fieldOptionID = "field_option_id"
        case textValue = "text_value"
        case numberValue = "number_value"
        case dateValue = "date_value"
        case booleanValue = "boolean_value"
    }
}

struct LoadedPhoto: Decodable, Sendable {
    let id: UUID
    let fieldID: UUID?

    enum CodingKeys: String, CodingKey {
        case id
        case fieldID = "field_id"
    }
}
