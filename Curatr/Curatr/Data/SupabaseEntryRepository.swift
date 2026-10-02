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
            options: SupabaseClientOptions(auth: .init(accessToken: { accountSession.accessToken }))
        )
    }

    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID {
        let params = SaveEntryParams(
            entryID: entry.id,
            listID: listID.rawValue,
            name: entry.trimmedName,
            rating: entry.rating,
            fieldValues: Self.fieldValueParams(from: entry)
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

    func loadRecent(limit: Int) async throws -> [RecentEntry] {
        let loaded: [LoadedRecentEntry]
        do {
            loaded = try await client
                .rpc("load_recent_entries", params: LoadRecentEntriesParams(limit: limit))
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

    func delete(entryID: EntryID) async throws {
        do {
            try await client.rpc("delete_entry", params: DeleteEntryParams(entryID: entryID.rawValue)).execute()
        } catch {
            throw EntryRepositoryError.classify(error, otherwise: .deleteFailed)
        }
    }

    /// One `FieldValueParam` per single-valued Field the Entry holds a value for, or one per
    /// selected Option for a Multi-Select — `.photo` is always omitted, per #65's scope
    /// (`FieldValue.photo` always carries `nil`; see `EntryDraft`'s own doc comment).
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
/// and every optional Rating left blank, hit that.
struct SaveEntryParams: Encodable, Sendable {
    let entryID: UUID
    let listID: UUID
    let name: String
    let rating: Double?
    let fieldValues: [FieldValueParam]

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
        case listID = "p_list_id"
        case name = "p_name"
        case rating = "p_rating"
        case fieldValues = "p_field_values"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entryID, forKey: .entryID)
        try container.encode(listID, forKey: .listID)
        try container.encode(name, forKey: .name)
        try container.encode(rating, forKey: .rating)
        try container.encode(fieldValues, forKey: .fieldValues)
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

/// `update_entry`'s parameters. `fieldIDs` is every Field the draft carries — the Fields the edit
/// covers, including ones left empty, whose stored values the backend clears — while `fieldValues`
/// is only the values it holds, shaped exactly as `save_entry`'s. `encode(to:)` is written out for
/// the same `p_rating` reason as `SaveEntryParams`.
struct UpdateEntryParams: Encodable, Sendable {
    let entryID: UUID
    let name: String
    let rating: Double?
    let fieldIDs: [UUID]
    let fieldValues: [FieldValueParam]

    init(entry: EntryDraft) {
        entryID = entry.id
        name = entry.trimmedName
        rating = entry.rating
        fieldIDs = entry.fieldValues.map(\.fieldID)
        fieldValues = SupabaseEntryRepository.fieldValueParams(from: entry)
    }

    enum CodingKeys: String, CodingKey {
        case entryID = "p_entry_id"
        case name = "p_name"
        case rating = "p_rating"
        case fieldIDs = "p_field_ids"
        case fieldValues = "p_field_values"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entryID, forKey: .entryID)
        try container.encode(name, forKey: .name)
        try container.encode(rating, forKey: .rating)
        try container.encode(fieldIDs, forKey: .fieldIDs)
        try container.encode(fieldValues, forKey: .fieldValues)
    }
}

struct LoadEntriesParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

struct LoadRecentEntriesParams: Encodable, Sendable {
    let limit: Int

    enum CodingKeys: String, CodingKey {
        case limit = "p_limit"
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

    /// Each value row is read through its Field's *current* Type, which `load_entries` labels it
    /// with — so a Single-Select widened to Multi-Select reads back as Multi-Select with nothing
    /// rewritten (ADR-0002). A row of a Type this build doesn't know, or one missing the column its
    /// Type reads, is dropped rather than failing the whole List.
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
        return Entry(id: EntryID(rawValue: id), name: name, rating: rating, fieldValues: fieldValues)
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
