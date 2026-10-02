import XCTest
@testable import Curatr

/// Covers `SupabaseEntryRepository.fieldValueParams(from:)` only — the pure Entry-to-RPC-params
/// mapping. The RPC call itself (`save_entry`, retry-safety, cap/RLS propagation) is covered at
/// the SQL level by `supabase/tests/database/save_entry_rpc.test.sql`, and end-to-end against a
/// real Supabase project by the (separate, slow) integration test target — not here, per #65's
/// Testing Decision.
final class SupabaseEntryRepositoryTests: XCTestCase {
    func testOmitsFieldValuesThatWereNeverSet() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID)])

        XCTAssertEqual(SupabaseEntryRepository.fieldValueParams(from: entry), [])
    }

    func testMapsATextFieldValue() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .text("Great pasta"))])

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [FieldValueParam(fieldID: fieldID, textValue: "Great pasta")]
        )
    }

    func testMapsANumberFieldValue() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .number(3))])

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [FieldValueParam(fieldID: fieldID, numberValue: 3)]
        )
    }

    func testMapsADateFieldValueAsADateOnlyString() {
        let fieldID = UUID()
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 20
        components.timeZone = TimeZone(identifier: "UTC")
        let date = Calendar(identifier: .iso8601).date(from: components)!
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .date(date))])

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [FieldValueParam(fieldID: fieldID, dateValue: "2026-09-20")]
        )
    }

    func testMapsABooleanFieldValue() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .boolean(true))])

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [FieldValueParam(fieldID: fieldID, booleanValue: true)]
        )
    }

    func testMapsASingleSelectFieldValue() {
        let fieldID = UUID()
        let optionID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .singleSelect(optionID))])

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [FieldValueParam(fieldID: fieldID, fieldOptionID: optionID)]
        )
    }

    func testMapsAMultiSelectFieldValueToOneRowPerSelectedOption() {
        let fieldID = UUID()
        let firstOptionID = UUID()
        let secondOptionID = UUID()
        let entry = EntryDraft(
            fieldValues: [FieldValueDraft(fieldID: fieldID, value: .multiSelect([firstOptionID, secondOptionID]))]
        )

        XCTAssertEqual(
            SupabaseEntryRepository.fieldValueParams(from: entry),
            [
                FieldValueParam(fieldID: fieldID, fieldOptionID: firstOptionID),
                FieldValueParam(fieldID: fieldID, fieldOptionID: secondOptionID),
            ]
        )
    }

    func testAlwaysSendsEveryArgumentEvenWhenTheEntryHasNoRating() throws {
        // PostgREST resolves an RPC by the argument names it was handed, so an omitted `p_rating`
        // doesn't reach `save_entry` with a null — it fails to find `save_entry` at all, and every
        // un-rated Entry is un-saveable.
        let params = SaveEntryParams(
            entryID: UUID(), listID: UUID(), name: "Padella", rating: nil, fieldValues: []
        )

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]
        XCTAssertEqual(
            Set(encoded.keys),
            ["p_entry_id", "p_list_id", "p_name", "p_rating", "p_field_values"]
        )
        XCTAssertTrue(encoded["p_rating"] is NSNull)
    }

    func testOmitsAPhotoFieldValueEvenIfPresent() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .photo(nil))])

        XCTAssertEqual(SupabaseEntryRepository.fieldValueParams(from: entry), [])
    }

    // MARK: Load

    func testReadsALoadedEntryWithEveryKindOfValue() throws {
        let json = """
        [{
            "id": "00000000-0000-0000-0000-0000000000e1",
            "name": "Padella",
            "rating": 8.5,
            "values": [
                {"field_id": "00000000-0000-0000-0000-0000000000f1", "type": "text", "text_value": "Pici"},
                {"field_id": "00000000-0000-0000-0000-0000000000f2", "type": "number", "number_value": 150},
                {"field_id": "00000000-0000-0000-0000-0000000000f3", "type": "date", "date_value": "2026-09-20"},
                {"field_id": "00000000-0000-0000-0000-0000000000f4", "type": "boolean", "boolean_value": false},
                {"field_id": "00000000-0000-0000-0000-0000000000f5", "type": "single_select",
                 "field_option_id": "00000000-0000-0000-0000-0000000000a1"},
                {"field_id": "00000000-0000-0000-0000-0000000000f6", "type": "multi_select",
                 "field_option_id": "00000000-0000-0000-0000-0000000000b2"},
                {"field_id": "00000000-0000-0000-0000-0000000000f6", "type": "multi_select",
                 "field_option_id": "00000000-0000-0000-0000-0000000000b1"}
            ]
        }]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 20
        components.timeZone = TimeZone(identifier: "UTC")
        let visitedOn = Calendar(identifier: .iso8601).date(from: components)!
        XCTAssertEqual(entries, [
            Entry(
                id: EntryID(rawValue: uuid("e1")),
                name: "Padella",
                rating: 8.5,
                fieldValues: [
                    uuid("f1"): .text("Pici"),
                    uuid("f2"): .number(150),
                    uuid("f3"): .date(visitedOn),
                    uuid("f4"): .boolean(false),
                    uuid("f5"): .singleSelect(uuid("a1")),
                    uuid("f6"): .multiSelect([uuid("b2"), uuid("b1")]),
                ]
            ),
        ])
    }

    func testReadsAnUnratedEntryWithNoValues() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": null, "values": []}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertEqual(entries, [Entry(id: EntryID(rawValue: uuid("e1")), name: "Bao", rating: nil, fieldValues: [:])])
    }

    func testReadsValuesOfATypeThisBuildDoesNotKnowAsAbsentRatherThanFailing() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": null, "values": [
            {"field_id": "00000000-0000-0000-0000-0000000000f1", "type": "hologram", "text_value": "?"}
        ]}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertEqual(entries.first?.fieldValues, [:])
    }

    func testReadsARecentEntryWithTheListItIsIn() throws {
        let json = """
        [{"list_id": "00000000-0000-0000-0000-0000000000c1",
          "entry": {"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": 7.0, "values": [
              {"field_id": "00000000-0000-0000-0000-0000000000f1", "type": "text", "text_value": "Buns"}
          ]}}]
        """

        let recent = try JSONDecoder().decode([LoadedRecentEntry].self, from: Data(json.utf8)).map(\.recentEntry)

        XCTAssertEqual(recent, [
            RecentEntry(
                listID: ListID(rawValue: uuid("c1")),
                entry: Entry(id: EntryID(rawValue: uuid("e1")), name: "Bao", rating: 7, fieldValues: [uuid("f1"): .text("Buns")])
            ),
        ])
    }

    // MARK: Update

    func testSendsEveryFieldTheEditCoversIncludingOnesItLeftEmpty() throws {
        let notesID = UUID()
        let priceID = UUID()
        var draft = EntryDraft(
            name: " Padella ",
            fieldValues: [FieldValueDraft(fieldID: notesID), FieldValueDraft(fieldID: priceID, value: .number(2))]
        )
        draft.setRating(nil)

        let params = UpdateEntryParams(entry: draft)

        XCTAssertEqual(params.entryID, draft.id)
        XCTAssertEqual(params.name, "Padella")
        XCTAssertEqual(params.fieldIDs, [notesID, priceID])
        XCTAssertEqual(params.fieldValues, [FieldValueParam(fieldID: priceID, numberValue: 2)])
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]
        XCTAssertEqual(
            Set(encoded.keys),
            ["p_entry_id", "p_name", "p_rating", "p_field_ids", "p_field_values"]
        )
        XCTAssertTrue(encoded["p_rating"] is NSNull)
    }

    private func uuid(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-0000000000" + suffix)!
    }
}
