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
}
