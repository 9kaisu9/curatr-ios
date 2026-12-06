import Foundation
import Supabase

/// The real `SchemaRepository`: a List's identity and its Schema against Postgres.
///
/// Three Postgres RPCs carry the Schema work — `create_list`, `save_schema`, `load_schema` (see
/// their migration). Each touches several tables at once and PostgREST can only ever express one
/// table per request, so a half-applied Schema would otherwise be reachable. The whole draft goes
/// over every time, not a diff: the client holds one `SchemaDraft` and saves it entire, and the
/// backend reconciles that against what is stored — including deciding whether a dropped Option is
/// a restore-merge or an outright delete, which is a question about stored `field_value` rows
/// rather than anything the client knows.
///
/// List identity — Name, description, icon, Visibility, Writing Style — goes through plain PostgREST reads and
/// writes on `list` instead. It needs no transaction (one table, one row) and, per ADR-0008, must
/// stay a path of its own: a Schema save never touches it and it never touches a Schema.
///
/// Regenerating a Share Link is the one List-identity write that is an RPC, `regenerate_share_link`:
/// the token lives in `share_link`, which has no client write policy at all so that it can only
/// ever change alongside Visibility or through that function.
///
/// Constructed from an `AccountSession`, exactly as `SupabaseEntryRepository` is and for the same
/// reason: `accountSession.accessToken` authenticates every request independent of
/// `SupabaseConfig.client`'s own live session, so an integration test can build one against a
/// disposable project with no `AuthSessionStore` or real Sign in with Apple involved.
actor SupabaseSchemaRepository: SchemaRepository {
    private let client: SupabaseClient
    private let accountID: AccountID

    init(accountSession: AccountSession) {
        accountID = accountSession.accountID
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    /// The List id is minted here rather than by Postgres, so a create retried after a lost reply
    /// lands on the same row instead of creating a second List — the same retry-safety `EntryDraft`
    /// has, for the same reason.
    func create(list: ListDetails, schema: SchemaDraft) async throws -> ListID {
        let listID = ListID()
        let params = CreateListParams(
            listID: listID.rawValue,
            name: list.name,
            description: list.description,
            icon: ListIconPayload(details: list),
            visibility: list.visibility.postgresValue,
            ratingEnabled: schema.ratingEnabled,
            ratingRequired: schema.ratingRequired,
            placesEnabled: schema.placesEnabled,
            placesRequired: schema.placesRequired,
            writingStyle: list.writingStyle.rawValue,
            fields: SchemaFieldParam.params(from: schema)
        )
        do {
            try await client.rpc("create_list", params: params).execute()
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .saveFailed)
        }
        return listID
    }

    func save(schema: SchemaDraft, for listID: ListID) async throws {
        let params = SaveSchemaParams(
            listID: listID.rawValue,
            ratingEnabled: schema.ratingEnabled,
            ratingRequired: schema.ratingRequired,
            placesEnabled: schema.placesEnabled,
            placesRequired: schema.placesRequired,
            fields: SchemaFieldParam.params(from: schema)
        )
        do {
            try await client.rpc("save_schema", params: params).execute()
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func load(listID: ListID) async throws -> SchemaDraft {
        let loaded: LoadedSchema
        do {
            loaded = try await client
                .rpc("load_schema", params: LoadSchemaParams(listID: listID.rawValue))
                .execute()
                .value
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .loadFailed)
        }
        return loaded.schemaDraft
    }

    func loadListDetails(listID: ListID) async throws -> ListDetails {
        let rows: [ListDetailsRow]
        do {
            rows = try await client
                .from("list")
                .select("name,description,icon,visibility,writing_style")
                .eq("id", value: listID.rawValue)
                .execute()
                .value
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .loadFailed)
        }
        // RLS makes another Account's List invisible rather than forbidden, so "no rows" covers
        // both a missing List and someone else's — the same deliberate conflation the RPCs make.
        guard let row = rows.first else { throw SchemaRepositoryError.listNotFound }
        return row.listDetails
    }

    func saveListDetails(_ details: ListDetails, for listID: ListID) async throws {
        let updatedRows: [UpdatedListIDRow]
        do {
            updatedRows = try await client
                .from("list")
                .update(ListDetailsUpdate(details: details))
                .eq("id", value: listID.rawValue)
                .select("id")
                .execute()
                .value
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .saveFailed)
        }
        // An unowned or missing id updates no rows at all rather than failing, so without this the
        // owner would be told a save succeeded that persisted nothing.
        guard !updatedRows.isEmpty else { throw SchemaRepositoryError.listNotFound }
    }

    func regenerateShareLink(for listID: ListID) async throws {
        do {
            try await client
                .rpc("regenerate_share_link", params: RegenerateShareLinkParams(listID: listID.rawValue))
                .execute()
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func delete(listID: ListID) async throws {
        do {
            try await client
                .rpc("delete_list", params: DeleteListParams(listID: listID.rawValue))
                .execute()
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .deleteFailed)
        }
    }

    /// Filtered on `account_id` explicitly rather than left to RLS: today's `list` RLS is owner-only
    /// so the two agree, but once Sharing (#87/#88) lets an Account see Lists it doesn't own, RLS
    /// alone would quietly turn "owned" into "visible".
    func loadOwnedLists() async throws -> [ListSummary] {
        let rows: [ListSummaryRow]
        do {
            rows = try await client
                .from("list")
                .select("id,name,description,icon,visibility,writing_style")
                .eq("account_id", value: accountID.rawValue)
                .order("created_at", ascending: false)
                .execute()
                .value
        } catch {
            throw SchemaRepositoryError.classify(error, otherwise: .loadFailed)
        }
        return rows.map(\.listSummary)
    }
}

// MARK: - Write parameters

/// `create_list`'s parameters, encoded as its Postgres argument names — `PostgrestClient`'s default
/// encoder uses each property's own key rather than converting to `snake_case`, so these
/// `CodingKeys` are load-bearing (the same trap `SaveEntryParams` documents).
///
/// `encode(to:)` is written out rather than synthesized for the sake of one line: the synthesized
/// one uses `encodeIfPresent` for an optional, so a List created with no icon would send no
/// `p_icon` key at all — and PostgREST resolves an RPC by the argument names it was given, so the
/// call would fail to find `create_list` rather than pass it a null.
struct CreateListParams: Encodable, Sendable {
    let listID: UUID
    let name: String
    let description: String
    let icon: ListIconPayload?
    let visibility: String
    let ratingEnabled: Bool
    let ratingRequired: Bool
    let placesEnabled: Bool
    let placesRequired: Bool
    let writingStyle: String
    let fields: [SchemaFieldParam]

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case name = "p_name"
        case description = "p_description"
        case icon = "p_icon"
        case visibility = "p_visibility"
        case ratingEnabled = "p_rating_enabled"
        case ratingRequired = "p_rating_required"
        case placesEnabled = "p_places_enabled"
        case placesRequired = "p_places_required"
        case writingStyle = "p_writing_style"
        case fields = "p_fields"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(listID, forKey: .listID)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(icon, forKey: .icon)
        try container.encode(visibility, forKey: .visibility)
        try container.encode(ratingEnabled, forKey: .ratingEnabled)
        try container.encode(ratingRequired, forKey: .ratingRequired)
        try container.encode(placesEnabled, forKey: .placesEnabled)
        try container.encode(placesRequired, forKey: .placesRequired)
        try container.encode(writingStyle, forKey: .writingStyle)
        try container.encode(fields, forKey: .fields)
    }
}

struct SaveSchemaParams: Encodable, Sendable {
    let listID: UUID
    let ratingEnabled: Bool
    let ratingRequired: Bool
    let placesEnabled: Bool
    let placesRequired: Bool
    let fields: [SchemaFieldParam]

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case ratingEnabled = "p_rating_enabled"
        case ratingRequired = "p_rating_required"
        case placesEnabled = "p_places_enabled"
        case placesRequired = "p_places_required"
        case fields = "p_fields"
    }
}

struct LoadSchemaParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

struct RegenerateShareLinkParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

struct DeleteListParams: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

/// One Field as `apply_schema_fields` expects it inside `p_fields`.
struct SchemaFieldParam: Encodable, Sendable, Equatable {
    let id: UUID
    let name: String
    let type: String
    let isRequired: Bool
    let position: Int
    let lowerBound: Double?
    let upperBound: Double?
    let options: [SchemaOptionParam]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case type
        case isRequired = "is_required"
        case position
        case lowerBound = "lower_bound"
        case upperBound = "upper_bound"
        case options
    }

    /// The whole draft as the backend's `p_fields`. Names are sent trimmed — the same
    /// `trimmedName` the builder validates and displays — so trailing whitespace a user never sees
    /// can't be what's stored. `position` comes from the draft's own array order rather than each
    /// Field's `position` property, so a reorder is reflected even if the two ever disagree.
    ///
    /// Bounds go over for every Field Type, not just Number: `SchemaDraft` keeps whatever a Field
    /// carried before a Type change, and discarding it here would make that change destructive in
    /// a way ADR-0002 doesn't ask for.
    static func params(from schema: SchemaDraft) -> [SchemaFieldParam] {
        schema.fields.enumerated().map { position, field in
            SchemaFieldParam(
                id: field.id,
                name: field.trimmedName,
                type: field.type.postgresValue,
                isRequired: field.isRequired,
                position: position,
                lowerBound: field.lowerBound,
                upperBound: field.upperBound,
                options: field.options.enumerated().map { optionPosition, option in
                    SchemaOptionParam(
                        id: option.id,
                        name: option.name.trimmingCharacters(in: .whitespacesAndNewlines),
                        retired: option.retired,
                        position: optionPosition
                    )
                }
            )
        }
    }
}

/// One Option as `apply_schema_fields` expects it. `inUse` is deliberately absent: it is computed
/// by `load_schema` from real `field_value` rows and never written back, so sending it would just
/// be the client telling the backend something the backend already knows better.
struct SchemaOptionParam: Encodable, Sendable, Equatable {
    let id: UUID
    let name: String
    let retired: Bool
    let position: Int
}

/// The `list` columns `saveListDetails` writes, and only those (ADR-0008: nothing Schema-related
/// belongs here). `encode(to:)` is written out rather than synthesized because the synthesized one
/// uses `encodeIfPresent` for an optional, which would omit `icon` entirely when it is `nil` —
/// leaving the icon a user has just removed still in the row.
struct ListDetailsUpdate: Encodable, Sendable {
    let name: String
    let description: String
    let icon: ListIconPayload?
    let visibility: String
    let writingStyle: String

    init(details: ListDetails) {
        name = details.name
        description = details.description
        icon = ListIconPayload(details: details)
        visibility = details.visibility.postgresValue
        writingStyle = details.writingStyle.rawValue
    }

    enum CodingKeys: String, CodingKey {
        case name, description, icon, visibility
        case writingStyle = "writing_style"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(icon, forKey: .icon)
        try container.encode(visibility, forKey: .visibility)
        try container.encode(writingStyle, forKey: .writingStyle)
    }
}

// MARK: - Read rows

/// What `load_schema` returns, and how it becomes the `SchemaDraft` the builder edits.
struct LoadedSchema: Decodable, Sendable, Equatable {
    let ratingEnabled: Bool
    let ratingRequired: Bool
    /// Absent from a backend predating Place, and read then as off.
    let placesEnabled: Bool?
    /// Absent from a backend predating required Places, and read then as not required.
    let placesRequired: Bool?
    let fields: [LoadedField]

    enum CodingKeys: String, CodingKey {
        case ratingEnabled = "rating_enabled"
        case ratingRequired = "rating_required"
        case placesEnabled = "places_enabled"
        case placesRequired = "places_required"
        case fields
    }

    /// An unrecognized Field Type drops the Field rather than failing the whole load: a Schema
    /// written by a newer build must still open in an older one, minus what it can't render, and
    /// the alternative is an owner locked out of editing a List entirely.
    var schemaDraft: SchemaDraft {
        SchemaDraft(
            fields: fields.compactMap(\.fieldDraft),
            ratingEnabled: ratingEnabled,
            ratingRequired: ratingRequired,
            placesEnabled: placesEnabled ?? false,
            placesRequired: placesRequired ?? false
        )
    }
}

struct LoadedField: Decodable, Sendable, Equatable {
    let id: UUID
    let name: String
    let type: String
    let isRequired: Bool
    let position: Int
    let lowerBound: Double?
    let upperBound: Double?
    let hasValues: Bool
    let missingCount: Int
    let options: [LoadedOption]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case type
        case isRequired = "is_required"
        case position
        case lowerBound = "lower_bound"
        case upperBound = "upper_bound"
        case hasValues = "has_values"
        case missingCount = "missing_count"
        case options
    }

    var fieldDraft: FieldDraft? {
        guard let type = FieldType(postgresValue: type) else { return nil }
        return FieldDraft(
            id: id,
            name: name,
            type: type,
            isRequired: isRequired,
            options: options.map(\.optionDraft),
            lowerBound: lowerBound,
            upperBound: upperBound,
            position: position,
            hasValues: hasValues,
            missingCount: missingCount
        )
    }
}

struct LoadedOption: Decodable, Sendable, Equatable {
    let id: UUID
    let name: String
    let retired: Bool
    let inUse: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case retired
        case inUse = "in_use"
    }

    var optionDraft: FieldOptionDraft {
        FieldOptionDraft(id: id, name: name, retired: retired, inUse: inUse)
    }
}

/// The `list` row behind `loadListDetails`. An icon that doesn't decode — an unknown kind, a colour
/// this build can't read — reads as no icon or the default colour rather than failing the load: an
/// icon is purely decorative (CONTEXT.md's List entry), so it is never worth blocking an edit over.
///
/// `writingStyle` is only there on a direct read of `list`: the sharing and Profile functions shape
/// this same row without it, since nobody reading those needs it. Missing, or a style this build
/// can't read, is Just the facts.
struct ListDetailsRow: Decodable, Sendable, Equatable {
    let name: String
    let description: String
    let icon: ListIconPayload?
    let visibility: String
    let writingStyle: String?

    enum CodingKeys: String, CodingKey {
        case name, description, icon, visibility
        case writingStyle = "writing_style"
    }

    var listDetails: ListDetails {
        ListDetails(
            name: name,
            description: description,
            visibility: Visibility(postgresValue: visibility) ?? .private,
            writingStyle: writingStyle.flatMap(WritingStyle.init(rawValue:)) ?? .justTheFacts,
            icon: icon?.listIcon,
            cardColor: icon?.cardColor ?? .defaultCard,
            fontColor: icon?.fontColor ?? .defaultFont,
            secondColor: icon?.secondColor
        )
    }
}

/// A `list` row behind `loadOwnedLists`: the id, plus the same flat columns `ListDetailsRow`
/// decodes — read through it rather than restated, so List identity's columns live in one place.
struct ListSummaryRow: Decodable, Sendable, Equatable {
    let id: UUID
    let details: ListDetailsRow

    enum CodingKeys: String, CodingKey {
        case id
    }

    init(from decoder: Decoder) throws {
        id = try decoder.container(keyedBy: CodingKeys.self).decode(UUID.self, forKey: .id)
        details = try ListDetailsRow(from: decoder)
    }

    var listSummary: ListSummary {
        ListSummary(id: ListID(rawValue: id), details: details.listDetails)
    }
}

private struct UpdatedListIDRow: Decodable, Sendable {
    let id: UUID
}

// MARK: - Icon

/// `list.icon`'s jsonb shape: the List's image and its colours, in one object so every RPC
/// that already carries `icon` carries the colours too. `kind` is "symbol", "photo", or "none" for
/// a List with colours but no image; a List with neither stores null. A colour is "#RRGGBB", or an
/// old preset's name, and is written back as it was read (`ListColor.stored`).
struct ListIconPayload: Codable, Sendable, Equatable {
    let kind: String
    let name: String?
    /// The font colour, named for the symbol it first coloured. Kept but not drawn (ADR-0018).
    let iconColor: String?
    /// The card colour.
    let backgroundColor: String?
    /// The second colour (ADR-0018), absent for automatic, so a List without one is stored as before.
    let storedSecondColor: String?
    /// The photo icon's object in the `photo` Storage bucket — the bytes themselves live there, not
    /// in the row (#105).
    let photoID: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case name
        case iconColor = "icon_color"
        case backgroundColor = "background_color"
        case storedSecondColor = "second_color"
        case photoID = "photo_id"
    }

    /// `nil` for a List with no image and the default colours, which stores null as before.
    init?(details: ListDetails) {
        let hasDefaultColors = details.cardColor == .defaultCard && details.fontColor == .defaultFont
            && details.secondColor == nil
        switch details.icon {
        case let .symbol(name):
            kind = "symbol"
            self.name = name
            photoID = nil
        case let .photo(photoID):
            kind = "photo"
            name = nil
            self.photoID = photoID.objectName
        case nil:
            guard !hasDefaultColors else { return nil }
            kind = "none"
            name = nil
            photoID = nil
        }
        iconColor = details.fontColor.stored
        backgroundColor = details.cardColor.stored
        storedSecondColor = details.secondColor?.stored
    }

    var listIcon: ListIcon? {
        switch kind {
        case "symbol":
            guard let name else { return nil }
            return .symbol(name: name)
        case "photo":
            guard let uuid = photoID.flatMap(UUID.init(uuidString:)) else { return nil }
            return .photo(PhotoID(rawValue: uuid))
        default:
            return nil
        }
    }

    /// A colour this build can't read falls back to the default, as a missing one does: a photo
    /// icon saved before it had colours reads as the white card it had then.
    var cardColor: ListColor { Self.color(backgroundColor) ?? .defaultCard }
    var fontColor: ListColor { Self.color(iconColor) ?? .defaultFont }
    /// nil, automatic, when it's missing or this build can't read it.
    var secondColor: ListColor? { Self.color(storedSecondColor) }

    private static func color(_ stored: String?) -> ListColor? {
        stored.flatMap(ListColor.init(stored:))
    }
}

// MARK: - Postgres spellings

/// `FieldType`'s own raw values are Swift-shaped (`singleSelect`), and the `field_type` Postgres
/// enum's are SQL-shaped (`single_select`). Bridged here rather than by respelling either: the raw
/// values are already persisted in `EntryDraft` fixtures and read by the builder UI.
extension FieldType {
    var postgresValue: String {
        switch self {
        case .text: "text"
        case .number: "number"
        case .date: "date"
        case .boolean: "boolean"
        case .singleSelect: "single_select"
        case .multiSelect: "multi_select"
        case .photo: "photo"
        }
    }

    init?(postgresValue: String) {
        guard let match = FieldType.allCases.first(where: { $0.postgresValue == postgresValue }) else {
            return nil
        }
        self = match
    }
}

extension Visibility {
    var postgresValue: String {
        switch self {
        case .private: "private"
        case .public: "public"
        }
    }

    init?(postgresValue: String) {
        switch postgresValue {
        case "private": self = .private
        case "public": self = .public
        default: return nil
        }
    }
}
