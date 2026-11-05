import XCTest
@testable import Curatr

/// Covers `SupabaseEntryExtractor`'s pure mapping only — building an `ExtractRequestField`/
/// `ExtractRequestSchema` from a `SchemaDraft`, and building the proposed `EntryDraft` from an
/// `ExtractResponse` — never the Edge Function call itself, which needs a real deployed function
/// and a real Claude call to exercise, per #68's Testing Decision (mirroring #67's own boundary:
/// `schema.ts`/`request.ts` are unit tested, `claude.ts` is not).
final class SupabaseEntryExtractorTests: XCTestCase {
    // MARK: Request

    func testRequestFieldMapsEachFieldTypeToTheEdgeFunctionsSnakeCaseNames() {
        let cases: [(FieldType, String)] = [
            (.text, "text"),
            (.number, "number"),
            (.date, "date"),
            (.boolean, "boolean"),
            (.singleSelect, "single_select"),
            (.multiSelect, "multi_select"),
            (.photo, "photo"),
        ]
        for (type, expected) in cases {
            let field = FieldDraft(type: type, position: 0)
            XCTAssertEqual(ExtractRequestField(field: field).type, expected)
        }
    }

    func testRequestFieldSendsOnlyLiveOptionNamesForASelectType() {
        let field = FieldDraft(
            type: .singleSelect,
            options: [
                FieldOptionDraft(name: "Italian"),
                FieldOptionDraft(name: "Discontinued", retired: true),
                FieldOptionDraft(name: "Thai"),
            ],
            position: 0
        )

        XCTAssertEqual(ExtractRequestField(field: field).options, ["Italian", "Thai"])
    }

    func testRequestFieldOmitsOptionsForANonSelectType() {
        let field = FieldDraft(type: .text, options: [FieldOptionDraft(name: "Should never appear")], position: 0)

        XCTAssertNil(ExtractRequestField(field: field).options)
    }

    func testRequestSchemaExcludesPhotoFields() {
        var schema = SchemaDraft()
        schema.addField(type: .text)
        schema.addField(type: .photo)

        let requestSchema = ExtractRequestSchema(schema: schema)

        XCTAssertEqual(requestSchema.fields.map(\.type), ["text"])
    }

    func testRequestBodyEncodesCurrentDateAsSnakeCase() throws {
        let body = ExtractRequestBody(
            transcript: "hello",
            currentDate: "2026-09-30",
            schema: ExtractRequestSchema(schema: SchemaDraft())
        )

        let data = try JSONEncoder().encode(body)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(json["current_date"] as? String, "2026-09-30")
    }

    func testRequestBodyCarriesTheListsWritingStyle() throws {
        for (style, wire) in [(WritingStyle.justTheFacts, "just_the_facts"), (.writtenUp, "written_up")] {
            let body = ExtractRequestBody(
                transcript: "hello",
                currentDate: "2026-09-30",
                schema: ExtractRequestSchema(schema: SchemaDraft()),
                writingStyle: style
            )

            let data = try JSONEncoder().encode(body)
            let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])

            XCTAssertEqual(json["writing_style"] as? String, wire)
        }
    }

    func testRequestBodyOmitsAlreadyFilledOnAFirstRecording() throws {
        let body = ExtractRequestBody(
            transcript: "hello",
            currentDate: "2026-09-30",
            schema: ExtractRequestSchema(schema: SchemaDraft())
        )

        let data = try JSONEncoder().encode(body)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNil(json["already_filled"])
    }

    func testAlreadyFilledListsWhatTheEntryHoldsAsTheAppShowsIt() throws {
        let cuisine = FieldDraft(name: "Cuisine", type: .text, position: 0)
        let notes = FieldDraft(name: "Notes", type: .text, position: 1)
        let snaps = FieldDraft(name: "Snaps", type: .photo, position: 2)
        let schema = SchemaDraft(fields: [cuisine, notes, snaps], ratingEnabled: true)
        var entry = EntryDraft(schema: schema)
        entry.setName("Padella")
        entry.setRating(8)
        entry.setFieldValue(.text("Italian"), for: cuisine.id)
        entry.setFieldValue(.photo([PhotoID()]), for: snaps.id)

        let filled = ExtractFilledValue.list(from: entry, schema: schema)

        XCTAssertEqual(
            filled,
            [
                ExtractFilledValue(name: "Name", value: "Padella"),
                ExtractFilledValue(name: "Rating", value: "8.0"),
                ExtractFilledValue(name: "Cuisine", value: "Italian"),
            ]
        )
    }

    func testRequestSchemaCarriesTheListsRatingEnabledFlag() {
        var enabled = SchemaDraft()
        enabled.setRatingEnabled(true)
        var disabled = SchemaDraft()
        disabled.setRatingEnabled(false)

        XCTAssertTrue(ExtractRequestSchema(schema: enabled).ratingEnabled)
        XCTAssertFalse(ExtractRequestSchema(schema: disabled).ratingEnabled)
    }

    // MARK: Response — Name

    func testEntryDraftSetsTheProposedNameWhenPresent() {
        let response = ExtractResponse(name: "Padella", fieldValues: [:])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())

        XCTAssertEqual(entry.name, "Padella")
        XCTAssertTrue(entry.nameWasProposedByVoice)
    }

    func testEntryDraftLeavesNameBlankAndUnproposedWhenNameIsNull() {
        let response = ExtractResponse(name: nil, fieldValues: [:])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())

        XCTAssertEqual(entry.name, "")
        XCTAssertFalse(entry.nameWasProposedByVoice)
    }

    // MARK: Response — Rating

    func testEntryDraftSetsTheRatingWhenPresent() {
        let response = ExtractResponse(name: nil, rating: 8, fieldValues: [:])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())

        XCTAssertEqual(entry.rating, 8)
    }

    func testEntryDraftLeavesRatingNilWhenAbsent() {
        let response = ExtractResponse(name: nil, fieldValues: [:])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())

        XCTAssertNil(entry.rating)
    }

    // MARK: Response — Favorite (#192)

    func testEntryDraftProposesTheMarkWhenTheSpeakerCalledItAFavourite() throws {
        let response = try JSONDecoder().decode(
            ExtractResponse.self, from: Data(#"{"name": "Bao", "favorite": true, "field_values": {}}"#.utf8)
        )

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())

        XCTAssertTrue(entry.isFavorite)
        XCTAssertTrue(entry.favoriteWasProposedByVoice)
    }

    func testEntryDraftLeavesTheMarkOffWhenItWasNotSaid() throws {
        let said = try JSONDecoder().decode(
            ExtractResponse.self, from: Data(#"{"name": "Bao", "favorite": false, "field_values": {}}"#.utf8)
        )
        let predating = try JSONDecoder().decode(
            ExtractResponse.self, from: Data(#"{"name": "Bao", "field_values": {}}"#.utf8)
        )

        for response in [said, predating] {
            let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: SchemaDraft())
            XCTAssertFalse(entry.isFavorite)
            XCTAssertFalse(entry.favoriteWasProposedByVoice)
        }
    }

    // MARK: Response — Field values

    func testEntryDraftMapsATextFieldValue() {
        let field = FieldDraft(type: .text, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .string("Great pasta")])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .text("Great pasta"))
        XCTAssertTrue(entry.fieldValue(for: field.id)?.wasProposedByVoice ?? false)
    }

    func testEntryDraftMapsANumberFieldValue() {
        let field = FieldDraft(type: .number, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .number(3)])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .number(3))
    }

    func testEntryDraftMapsADateFieldValue() {
        let field = FieldDraft(type: .date, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .string("2026-09-20")])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 20
        components.timeZone = TimeZone(identifier: "UTC")
        let expected = Calendar(identifier: .iso8601).date(from: components)!
        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .date(expected))
    }

    func testEntryDraftMapsABooleanFieldValue() {
        let field = FieldDraft(type: .boolean, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .boolean(true)])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .boolean(true))
    }

    func testEntryDraftMapsASingleSelectFieldValueByOptionName() {
        let italian = FieldOptionDraft(name: "Italian")
        let field = FieldDraft(type: .singleSelect, options: [italian, FieldOptionDraft(name: "Thai")], position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .string("Italian")])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .singleSelect(italian.id))
    }

    func testEntryDraftLeavesASingleSelectFieldBlankWhenTheNamedOptionIsRetired() {
        let discontinued = FieldOptionDraft(name: "Discontinued", retired: true)
        let field = FieldDraft(type: .singleSelect, options: [discontinued], position: 0)
        let schema = SchemaDraft(fields: [field])
        // Defensive: the model was never offered a retired Option's name, but a value here
        // shouldn't ever resolve to it if it somehow arrives.
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .string("Discontinued")])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertNil(entry.fieldValue(for: field.id)?.value)
    }

    func testEntryDraftMapsAMultiSelectFieldValueByOptionNames() {
        let vegetarian = FieldOptionDraft(name: "Vegetarian")
        let vegan = FieldOptionDraft(name: "Vegan")
        let field = FieldDraft(type: .multiSelect, options: [vegetarian, vegan], position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(
            name: nil,
            fieldValues: [field.id.uuidString: .stringArray(["Vegetarian", "Vegan"])]
        )

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertEqual(entry.fieldValue(for: field.id)?.value, .multiSelect([vegetarian.id, vegan.id]))
    }

    func testEntryDraftSkipsUnmatchedMultiSelectNamesAndLeavesBlankIfNoneMatch() {
        let vegetarian = FieldOptionDraft(name: "Vegetarian")
        let field = FieldDraft(type: .multiSelect, options: [vegetarian], position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .stringArray(["Made Up"])])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertNil(entry.fieldValue(for: field.id)?.value)
    }

    func testEntryDraftLeavesAFieldBlankAndUnproposedWhenItsRawValueIsNull() {
        let field = FieldDraft(type: .text, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [field.id.uuidString: .null])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertNil(entry.fieldValue(for: field.id)?.value)
        XCTAssertFalse(entry.fieldValue(for: field.id)?.wasProposedByVoice ?? true)
    }

    func testEntryDraftLeavesAFieldBlankWhenItsIDIsMissingFromFieldValuesEntirely() {
        let field = FieldDraft(type: .text, position: 0)
        let schema = SchemaDraft(fields: [field])
        let response = ExtractResponse(name: nil, fieldValues: [:])

        let entry = SupabaseEntryExtractor.entryDraft(from: response, schema: schema)

        XCTAssertNil(entry.fieldValue(for: field.id)?.value)
    }
}
