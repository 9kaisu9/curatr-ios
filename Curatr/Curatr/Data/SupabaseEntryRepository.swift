import Foundation
import Supabase

/// The real `EntryRepository`: `save_entry` (a single Postgres RPC, see its migration) inserts the
/// `entry` row and every `field_value` row for a typed Entry in one transaction, so a partial write
/// can never occur — per ADR-0001 and #65. Requires an `AccountSession` to construct;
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
            throw EntryRepositoryError.classify(error)
        }
        return EntryID(rawValue: entry.id)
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

    private static let dateOnlyFormatter: DateFormatter = {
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
