import Foundation
import Supabase

/// The real `EntryExtractor`: calls the deployed `extract-entry` Edge Function (#67) with the
/// final transcript and the List's Schema, and turns its proposal into an `EntryDraft` with every
/// proposed value flagged `wasProposedByVoice` — per #68. A Field the transcript genuinely didn't
/// mention comes back `null` and is left exactly as blank, with no third "proposed but empty"
/// state: only a value extraction actually filled gets `setProposedFieldValue`. Requires an
/// `AccountSession` to construct, exactly like `SupabaseEntryRepository`, so it authenticates
/// independently of `SupabaseConfig.client`'s own live session.
///
/// On a List that uses Places, extraction answers with a place phrase as spoken ("Padella in
/// Borough"), which `placeResolver` looks up on the device; its top match is the proposed Place
/// (#139). No phrase, or no match, proposes none.
actor SupabaseEntryExtractor: EntryExtractor {
    private let client: SupabaseClient
    private let placeResolver: PlaceResolver

    init(accountSession: AccountSession, placeResolver: PlaceResolver = MapKitPlaceResolver()) {
        self.placeResolver = placeResolver
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func extract(
        transcript: String,
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle
    ) async throws -> EntryDraft {
        let filled = alreadyFilled.map { ExtractFilledValue.list(from: $0, schema: schema) } ?? []
        let body = ExtractRequestBody(
            transcript: transcript,
            currentDate: Self.currentDateFormatter.string(from: Date()),
            schema: ExtractRequestSchema(schema: schema),
            alreadyFilled: filled.isEmpty ? nil : filled,
            writingStyle: writingStyle
        )
        let response: ExtractResponse
        do {
            response = try await client.functions.invoke("extract-entry", options: FunctionInvokeOptions(body: body))
        } catch {
            throw EntryExtractorError.classify(error)
        }
        let place = await Self.proposedPlace(for: response, schema: schema, resolver: placeResolver)
        return Self.entryDraft(from: response, schema: schema, place: place)
    }

    /// The Place to propose for what extraction heard: `resolver`'s top match for the phrase, or
    /// `nil` with no phrase, no match, or a List that doesn't use Places — whatever the function
    /// answered, so a stray phrase is never looked up for nothing.
    static func proposedPlace(for response: ExtractResponse, schema: SchemaDraft, resolver: PlaceResolver) async -> Place? {
        guard schema.placesEnabled,
            let phrase = response.place?.trimmingCharacters(in: .whitespacesAndNewlines),
            !phrase.isEmpty
        else { return nil }
        return await resolver.topMatch(for: phrase)
    }

    /// Builds the proposed `EntryDraft`: `response.name` (if any) becomes the proposed Name, and
    /// each Field in `schema` gets a proposed value only where `response.fieldValues` actually
    /// carries one for it — everything else is left exactly as `EntryDraft(schema:)` starts it,
    /// i.e. blank and unproposed. `place` is the Place already resolved for it, if any.
    static func entryDraft(from response: ExtractResponse, schema: SchemaDraft, place: Place? = nil) -> EntryDraft {
        var entry = EntryDraft(schema: schema)
        if let name = response.name {
            entry.setProposedName(name)
        }
        if let rating = response.rating {
            entry.setProposedRating(rating)
        }
        if let place {
            entry.setProposedPlace(place)
        }
        if response.favorite {
            entry.setProposedFavorite(true)
        }
        for field in schema.fields {
            guard let value = fieldValue(for: field, raw: response.fieldValues[field.id.uuidString]) else { continue }
            entry.setProposedFieldValue(value, for: field.id)
        }
        return entry
    }

    /// Maps one extracted JSON value onto `field`'s `FieldValue`, or `nil` when the transcript
    /// didn't mention it (`raw` missing/`.null`) — or, defensively, when `raw`'s shape doesn't
    /// match what `field.type` expects (shouldn't happen given the Edge Function's `strict`-mode
    /// schema, but treated the same as "nothing to propose" rather than crashing).
    static func fieldValue(for field: FieldDraft, raw: ExtractedFieldValue?) -> FieldValue? {
        switch (field.type, raw) {
        case (_, nil), (_, .null):
            return nil
        case let (.text, .string(text)):
            return .text(text)
        case let (.number, .number(number)):
            return .number(number)
        case let (.date, .string(dateString)):
            guard let date = dateOnlyFormatter.date(from: dateString) else { return nil }
            return .date(date)
        case let (.boolean, .boolean(boolean)):
            return .boolean(boolean)
        case let (.singleSelect, .string(name)):
            guard let optionID = liveOptionID(named: name, in: field.options) else { return nil }
            return .singleSelect(optionID)
        case let (.multiSelect, .stringArray(names)):
            let optionIDs = names.compactMap { liveOptionID(named: $0, in: field.options) }
            return optionIDs.isEmpty ? nil : .multiSelect(optionIDs)
        default:
            return nil
        }
    }

    /// The id of the live (non-retired) Option named `name` on `options` — a retired Option's name
    /// was never offered to the model (`ExtractRequestField` omits it), so a match here always
    /// means the model chose from what it was actually given.
    private static func liveOptionID(named name: String, in options: [FieldOptionDraft]) -> FieldOptionDraft.ID? {
        options.first { !$0.retired && $0.name == name }?.id
    }

    /// Parses a date *value* extraction proposes — always UTC, since a date-only value has no real
    /// timezone of its own (a calendar day, not an instant).
    private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Formats *today*, in the device's own local timezone rather than UTC — unlike a date value
    /// extraction proposes, "today" means wherever the speaker actually is right now, so "yesterday"
    /// resolves against their local calendar day, not the server's.
    private static let currentDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

// MARK: - Request

/// `extract-entry`'s request body, matching `supabase/functions/extract-entry/request.ts`'s
/// `{transcript, current_date, schema, already_filled?, writing_style?}` contract verbatim.
struct ExtractRequestBody: Encodable, Sendable {
    let transcript: String
    /// Today's date in the device's own local timezone (`yyyy-MM-dd`) — lets the model resolve a
    /// relative date like "yesterday" against wherever the speaker actually is, since Claude has
    /// no clock of its own and this value would otherwise vary per call and break the system
    /// prompt's cacheability if it lived there instead.
    let currentDate: String
    let schema: ExtractRequestSchema
    /// What the Entry already holds, for a follow-up recording — omitted entirely on a first one.
    var alreadyFilled: [ExtractFilledValue]? = nil
    /// The List's Writing Style, read off the List rather than the speaker.
    var writingStyle: WritingStyle = .justTheFacts

    enum CodingKeys: String, CodingKey {
        case transcript
        case currentDate = "current_date"
        case schema
        case alreadyFilled = "already_filled"
        case writingStyle = "writing_style"
    }
}

/// One value an Entry already holds, named and worded as the Voice Entry checklist shows it — the
/// model reads it as context, so readable text beats the wire format of each Field Type.
struct ExtractFilledValue: Encodable, Equatable, Sendable {
    let name: String
    let value: String

    /// Every value `entry` holds for something extraction can fill: Name, Rating and each
    /// non-Photo Field, in checklist order.
    static func list(from entry: EntryDraft, schema: SchemaDraft) -> [ExtractFilledValue] {
        let prompt = VoiceEntryPrompt(schema: schema)
        return prompt.toCover.compactMap { item in
            prompt.value(of: item, in: entry).map { ExtractFilledValue(name: item.name, value: $0) }
        }
    }
}

struct ExtractRequestSchema: Encodable, Sendable {
    let fields: [ExtractRequestField]
    /// Whether this List's Entries carry a Rating at all — independent of `fields`, since Rating
    /// is a fixed per-Entry attribute, never a user-defined Field. Tells the Edge Function whether
    /// to ask the model for one at all (`schema.ts`'s `buildExtractionJsonSchema`).
    let ratingEnabled: Bool
    /// Whether this List's Entries carry a Place — like Rating, never a Field (ADR-0010). Tells the
    /// Edge Function whether to ask the model for a place phrase.
    let placesEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case fields
        case ratingEnabled = "rating_enabled"
        case placesEnabled = "places_enabled"
    }

    /// Every Field but Photo — Photo has no working capture yet and so nothing for extraction to
    /// propose, matching the Edge Function's own `extractableFields` filter.
    init(schema: SchemaDraft) {
        fields = schema.fields.filter { $0.type != .photo }.map(ExtractRequestField.init)
        ratingEnabled = schema.ratingEnabled
        placesEnabled = schema.placesEnabled
    }
}

struct ExtractRequestField: Encodable, Sendable {
    let id: String
    let name: String
    let type: String
    /// Live (non-retired) Option names only, in picker order — a retired Option is never offered
    /// to the model as something it could propose. `nil` (omitted entirely) for a Field Type that
    /// doesn't take Options.
    let options: [String]?

    init(field: FieldDraft) {
        id = field.id.uuidString
        name = field.name
        type = Self.serverType(for: field.type)
        options = field.type.needsOptions ? field.options.filter { !$0.retired }.map(\.name) : nil
    }

    /// `request.ts`'s `FieldType` uses `snake_case`; the client's own `FieldType` enum uses
    /// `camelCase` raw values, so the two need an explicit mapping rather than `rawValue`.
    private static func serverType(for type: FieldType) -> String {
        switch type {
        case .text: "text"
        case .number: "number"
        case .date: "date"
        case .boolean: "boolean"
        case .singleSelect: "single_select"
        case .multiSelect: "multi_select"
        case .photo: "photo"
        }
    }
}

// MARK: - Response

/// `extract-entry`'s success response: `{name, rating, place, favorite, field_values}`, matching
/// `supabase/functions/extract-entry/types.ts`'s `ExtractionProposal` verbatim.
struct ExtractResponse: Decodable, Sendable {
    let name: String?
    /// `nil` whenever the transcript didn't state one, or whenever the request's `rating_enabled`
    /// was false (the model was never asked). On Curatr's own 0-10 scale, per `RatingFieldControl`.
    /// Defaulted so existing test call sites that predate Rating extraction still compile.
    let rating: Double?
    /// Where the transcript says the Entry happened, worded as spoken — a phrase to look up, not a
    /// Place. `nil` when none was stated, or the List doesn't use Places (the model was never
    /// asked), and from a function deployed before #139, which sends no key at all.
    let place: String?
    /// Whether the speaker explicitly called the Entry a favourite (#192). Read as `false` from a
    /// function deployed before Favorites, which sends no key at all.
    let favorite: Bool

    init(
        name: String?,
        rating: Double? = nil,
        place: String? = nil,
        favorite: Bool = false,
        fieldValues: [String: ExtractedFieldValue]
    ) {
        self.name = name
        self.rating = rating
        self.place = place
        self.favorite = favorite
        self.fieldValues = fieldValues
    }
    /// Keyed by `ExtractRequestField.id` (a Field's `id.uuidString`) — one entry per Field sent in
    /// the request, per the Edge Function's null-in-required contract.
    let fieldValues: [String: ExtractedFieldValue]

    enum CodingKeys: String, CodingKey {
        case name
        case rating
        case place
        case favorite
        case fieldValues = "field_values"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        rating = try container.decodeIfPresent(Double.self, forKey: .rating)
        place = try container.decodeIfPresent(String.self, forKey: .place)
        favorite = try container.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        fieldValues = try container.decode([String: ExtractedFieldValue].self, forKey: .fieldValues)
    }
}

/// One raw `field_values` entry: shape depends on the Field Type that produced it, so this decodes
/// whichever JSON value actually arrived rather than assuming one.
enum ExtractedFieldValue: Decodable, Sendable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case stringArray([String])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .boolean(boolValue)
        } else if let numberValue = try? container.decode(Double.self) {
            self = .number(numberValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let arrayValue = try? container.decode([String].self) {
            self = .stringArray(arrayValue)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported extraction field value")
        }
    }
}
