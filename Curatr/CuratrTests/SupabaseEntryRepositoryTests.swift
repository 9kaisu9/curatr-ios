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
            entryID: UUID(), listID: UUID(), name: "Padella", rating: nil, fieldValues: [], photos: [], place: nil,
            isFavorite: false
        )

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]
        XCTAssertEqual(
            Set(encoded.keys),
            ["p_entry_id", "p_list_id", "p_name", "p_rating", "p_field_values", "p_photos", "p_place", "p_favorite"]
        )
        XCTAssertTrue(encoded["p_rating"] is NSNull)
    }

    func testLeavesAPhotoFieldValueOutOfTheFieldValuesSinceItsPhotosAreSentApart() {
        let fieldID = UUID()
        let entry = EntryDraft(fieldValues: [FieldValueDraft(fieldID: fieldID, value: .photo([PhotoID()]))])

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

    func testReadsWhenAnEntryWasAddedToTheSecond() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": null, "values": [],
          "added_at": "2026-03-01T22:30:05.123456+00:00"}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertEqual(entries.first?.addedAt, ISO8601DateFormatter().date(from: "2026-03-01T22:30:05Z"))
    }

    func testEncodesAnImportedEntryAsSaveEntryTakesIt() throws {
        var draft = EntryDraft(id: uuid("e1"), fieldValues: [FieldValueDraft(fieldID: uuid("f1"), value: .text("Buns"))])
        draft.setName(" Bao ")

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ImportedEntryParam(draft: draft))) as! [String: Any]

        XCTAssertEqual(json["entry_id"] as? String, uuid("e1").uuidString)
        XCTAssertEqual(json["name"] as? String, "Bao")
        XCTAssertTrue(json["rating"] is NSNull)
        XCTAssertTrue(json["place"] is NSNull)
        XCTAssertEqual(json["favorite"] as? Bool, false)
        XCTAssertEqual((json["field_values"] as? [[String: Any]])?.first?["text_value"] as? String, "Buns")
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
            ["p_entry_id", "p_name", "p_rating", "p_field_ids", "p_field_values", "p_photos", "p_place", "p_favorite"]
        )
        XCTAssertTrue(encoded["p_rating"] is NSNull)
    }

    // MARK: Recent Entries' filters (#300)

    func testRecentEntriesWithNoCriteriaSendOnlyTheLimit() throws {
        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(LoadRecentEntriesParams(limit: 50, criteria: RecentEntryCriteria()))
        ) as! [String: Any]

        // Exactly what a backend from before #300 takes, so home keeps loading during a rollout.
        XCTAssertEqual(Set(encoded.keys), ["p_limit"])
    }

    func testRecentEntriesSendEveryCriterionThatNarrows() throws {
        let listID = ListID(rawValue: uuid("a1"))
        let criteria = RecentEntryCriteria(
            listIDs: [listID],
            favoritesOnly: true,
            changedSince: ISO8601DateFormatter().date(from: "2026-12-10T15:30:00Z"),
            change: .changed,
            ratingMin: 7,
            ratingMax: 9.5
        )

        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(LoadRecentEntriesParams(limit: 50, criteria: criteria))
        ) as! [String: Any]

        XCTAssertEqual(encoded["p_list_ids"] as? [String], [listID.rawValue.uuidString])
        XCTAssertEqual(encoded["p_favorites_only"] as? Bool, true)
        XCTAssertEqual(encoded["p_changed_since"] as? String, "2026-12-10T15:30:00Z")
        XCTAssertEqual(encoded["p_change"] as? String, "changed")
        XCTAssertEqual(encoded["p_rating_min"] as? Double, 7)
        XCTAssertEqual(encoded["p_rating_max"] as? Double, 9.5)
    }

    // MARK: Photos

    func testSendsTheMainPhotoAndEachFieldsPhotosInOrder() throws {
        let snapsID = UUID()
        let menusID = UUID()
        let mainPhoto = PhotoID(rawValue: uuid("c0"))
        var draft = EntryDraft(fieldValues: [
            FieldValueDraft(fieldID: snapsID, value: .photo([PhotoID(rawValue: uuid("c1")), PhotoID(rawValue: uuid("c2"))])),
            FieldValueDraft(fieldID: menusID, value: .photo([PhotoID(rawValue: uuid("c3"))])),
        ])
        draft.setMainPhoto(mainPhoto)

        XCTAssertEqual(SupabaseEntryRepository.photoParams(from: draft), [
            PhotoParam(id: uuid("c0"), fieldID: nil, position: 0),
            PhotoParam(id: uuid("c1"), fieldID: snapsID, position: 0),
            PhotoParam(id: uuid("c2"), fieldID: snapsID, position: 1),
            PhotoParam(id: uuid("c3"), fieldID: menusID, position: 0),
        ])
        XCTAssertEqual(UpdateEntryParams(entry: draft).photos, SupabaseEntryRepository.photoParams(from: draft))
    }

    func testSendsAMainPhotoWithAnExplicitNullField() throws {
        // `field_id` null is what marks the Main Photo; an absent key would read the same in
        // Postgres, but saying it outright keeps the two kinds of Photo visibly distinct.
        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(PhotoParam(id: uuid("c0"), fieldID: nil, position: 0))
        ) as! [String: Any]

        XCTAssertEqual(Set(encoded.keys), ["id", "field_id", "position"])
        XCTAssertTrue(encoded["field_id"] is NSNull)
    }

    func testReadsALoadedEntrysMainPhotoAndEachFieldsPhotosInOrder() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": null, "values": [],
          "photos": [
            {"id": "00000000-0000-0000-0000-0000000000c0", "field_id": null, "position": 0},
            {"id": "00000000-0000-0000-0000-0000000000c2", "field_id": "00000000-0000-0000-0000-0000000000f1", "position": 0},
            {"id": "00000000-0000-0000-0000-0000000000c1", "field_id": "00000000-0000-0000-0000-0000000000f1", "position": 1}
          ]}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertEqual(entries.first?.mainPhoto, PhotoID(rawValue: uuid("c0")))
        XCTAssertEqual(
            entries.first?.fieldValues[uuid("f1")],
            .photo([PhotoID(rawValue: uuid("c2")), PhotoID(rawValue: uuid("c1"))])
        )
    }

    func testReadsAnEntryLoadedWithoutPhotosAsHavingNone() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": null, "values": []}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertNil(entries.first?.mainPhoto)
        XCTAssertEqual(entries.first?.photoIDs, [])
    }

    func testNamesAPhotosStorageObjectByItsLowercasedID() {
        // Postgres renders a uuid lowercase, and Storage's policies match the object name against
        // `photo.id::text`, so Swift's uppercase `uuidString` would name an object no row claims.
        let id = UUID(uuidString: "0F8FAD5B-D9CB-469F-A165-70867728950E")!

        XCTAssertEqual(PhotoID(rawValue: id).objectName, "0f8fad5b-d9cb-469f-a165-70867728950e")
    }

    // MARK: Favorite (#192)

    func testSavingSendsTheMark() throws {
        var draft = EntryDraft()
        draft.setFavorite(true)
        let params = SaveEntryParams(
            entryID: draft.id, listID: UUID(), name: "Bao", rating: nil, fieldValues: [], photos: [], place: nil,
            isFavorite: draft.isFavorite
        )

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]

        XCTAssertEqual(encoded["p_favorite"] as? Bool, true)
    }

    func testAnEditSendsTheDraftsMark() throws {
        var draft = EntryDraft(name: "Bao")
        draft.setFavorite(true)

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(UpdateEntryParams(entry: draft))) as! [String: Any]

        XCTAssertEqual(encoded["p_favorite"] as? Bool, true)
    }

    func testTheOneTapToggleSendsOnlyTheEntryAndTheMark() throws {
        let params = SetEntryFavoriteParams(entryID: uuid("e1"), isFavorite: false)

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]

        XCTAssertEqual(Set(encoded.keys), ["p_entry_id", "p_favorite"])
        XCTAssertEqual(encoded["p_favorite"] as? Bool, false)
    }

    func testReadsALoadedEntrysMark() throws {
        let json = """
        [{"id": "00000000-0000-0000-0000-0000000000e1", "name": "Bao", "rating": 6, "values": [], "favorite": true},
         {"id": "00000000-0000-0000-0000-0000000000e2", "name": "Padella", "rating": null, "values": []}]
        """

        let entries = try JSONDecoder().decode([LoadedEntry].self, from: Data(json.utf8)).map(\.entry)

        XCTAssertEqual(entries.map(\.isFavorite), [true, false])
    }

    private func uuid(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-0000000000" + suffix)!
    }
}
