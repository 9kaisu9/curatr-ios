import Supabase
import XCTest
@testable import Curatr

/// Covers the pure `SchemaDraft`/`ListDetails`-to-and-from-payload mapping only. The RPCs
/// themselves — the Type lock, Field soft-delete, Option retire-vs-delete, collision-on-restore
/// merging, and the 'CT002' cross-Account rejection — are covered at the SQL level by
/// `supabase/tests/database/schema_rpcs.test.sql`, and end to end against a real Supabase project
/// by the (separate, slow) integration test target. Same split #65 settled for the Entry path.
final class SupabaseSchemaRepositoryTests: XCTestCase {
    // MARK: - Draft to params

    func testSendsEachFieldsPositionFromTheDraftsOwnOrder() {
        var draft = SchemaDraft()
        draft.addField(type: .text)
        draft.addField(type: .number)
        draft.moveField(from: 0, to: 1)

        XCTAssertEqual(SchemaFieldParam.params(from: draft).map(\.position), [0, 1])
        XCTAssertEqual(SchemaFieldParam.params(from: draft).map(\.type), ["number", "text"])
    }

    func testSendsFieldAndOptionNamesTrimmed() {
        let draft = SchemaDraft(fields: [
            FieldDraft(
                name: "  Cuisine  ",
                type: .singleSelect,
                options: [FieldOptionDraft(name: " Italian ")],
                position: 0
            ),
        ])

        let field = SchemaFieldParam.params(from: draft)[0]
        XCTAssertEqual(field.name, "Cuisine")
        XCTAssertEqual(field.options[0].name, "Italian")
    }

    func testSendsFieldTypesUnderTheirPostgresSpellings() {
        let draft = SchemaDraft(fields: FieldType.allCases.enumerated().map { position, type in
            FieldDraft(type: type, position: position)
        })

        XCTAssertEqual(
            SchemaFieldParam.params(from: draft).map(\.type),
            ["text", "number", "date", "boolean", "single_select", "multi_select", "photo"]
        )
    }

    func testSendsAnOptionsRetiredFlagAndItsPositionButNeverInUse() throws {
        let draft = SchemaDraft(fields: [
            FieldDraft(
                type: .singleSelect,
                options: [
                    FieldOptionDraft(name: "Italian", inUse: true),
                    FieldOptionDraft(name: "Thai", retired: true),
                ],
                position: 0
            ),
        ])

        let options = SchemaFieldParam.params(from: draft)[0].options
        XCTAssertEqual(options.map(\.retired), [false, true])
        XCTAssertEqual(options.map(\.position), [0, 1])

        // `inUse` is the backend's own answer, computed from real Entries — sending it back would
        // let a stale client overwrite the truth.
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(options[0]))
        XCTAssertEqual(Set((encoded as! [String: Any]).keys), ["id", "name", "retired", "position"])
    }

    func testSendsNumberBounds() {
        let draft = SchemaDraft(fields: [
            FieldDraft(type: .number, lowerBound: 1, upperBound: 4, position: 0),
        ])

        XCTAssertEqual(SchemaFieldParam.params(from: draft)[0].lowerBound, 1)
        XCTAssertEqual(SchemaFieldParam.params(from: draft)[0].upperBound, 4)
    }

    func testEncodesParamsUnderThePostgresArgumentNames() throws {
        let params = SaveSchemaParams(
            listID: UUID(), ratingEnabled: true, ratingRequired: false, placesEnabled: false, placesRequired: false, fields: []
        )

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]
        XCTAssertEqual(
            Set(encoded.keys),
            ["p_list_id", "p_rating_enabled", "p_rating_required", "p_places_enabled", "p_places_required", "p_fields"]
        )
    }

    func testAlwaysSendsEveryCreateArgumentEvenWhenTheIconIsUnset() throws {
        // PostgREST resolves an RPC by the argument names it was handed, so an omitted `p_icon`
        // doesn't reach `create_list` with a null — it fails to find `create_list` at all.
        let params = CreateListParams(
            listID: UUID(),
            name: "Coffee",
            description: "",
            icon: nil,
            visibility: "private",
            ratingEnabled: true,
            ratingRequired: false,
            placesEnabled: false,
            placesRequired: false,
            writingStyle: "written_up",
            fields: []
        )

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as! [String: Any]
        XCTAssertEqual(
            Set(encoded.keys),
            [
                "p_list_id", "p_name", "p_description", "p_icon", "p_visibility",
                "p_rating_enabled", "p_rating_required", "p_places_enabled", "p_places_required",
                "p_writing_style", "p_fields",
            ]
        )
        XCTAssertTrue(encoded["p_icon"] is NSNull)
        XCTAssertEqual(encoded["p_writing_style"] as? String, "written_up")
    }

    // MARK: - Loaded rows to draft

    func testBuildsADraftWithEveryPieceOfLoadTimeMetadata() throws {
        let fieldID = UUID()
        let optionID = UUID()
        let loaded = try decodeSchema("""
        {
          "rating_enabled": true,
          "rating_required": true,
          "fields": [{
            "id": "\(fieldID.uuidString)", "name": "Cuisine", "type": "single_select",
            "is_required": true, "position": 0, "lower_bound": null, "upper_bound": null,
            "has_values": true, "missing_count": 3,
            "options": [
              {"id": "\(optionID.uuidString)", "name": "Italian", "retired": true, "in_use": true}
            ]
          }]
        }
        """)

        let draft = loaded.schemaDraft
        XCTAssertTrue(draft.ratingEnabled)
        XCTAssertTrue(draft.ratingRequired)
        XCTAssertEqual(draft.fields.count, 1)
        XCTAssertEqual(draft.fields[0].id, fieldID)
        XCTAssertEqual(draft.fields[0].name, "Cuisine")
        XCTAssertEqual(draft.fields[0].type, .singleSelect)
        XCTAssertTrue(draft.fields[0].isRequired)
        XCTAssertTrue(draft.fields[0].hasValues)
        XCTAssertEqual(draft.fields[0].missingCount, 3)
        XCTAssertEqual(draft.fields[0].options, [FieldOptionDraft(id: optionID, name: "Italian", retired: true, inUse: true)])
    }

    func testDropsAFieldWhoseTypeThisBuildDoesNotKnow() throws {
        let loaded = try decodeSchema("""
        {
          "rating_enabled": false, "rating_required": false,
          "fields": [
            {"id": "\(UUID().uuidString)", "name": "Location", "type": "geo_point",
             "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
             "has_values": false, "missing_count": 0, "options": []},
            {"id": "\(UUID().uuidString)", "name": "Notes", "type": "text",
             "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null,
             "has_values": false, "missing_count": 0, "options": []}
          ]
        }
        """)

        // A Schema written by a newer build still opens, minus what this one can't render — the
        // alternative is an owner locked out of editing the List at all.
        XCTAssertEqual(loaded.schemaDraft.fields.map(\.name), ["Notes"])
    }

    // MARK: - List identity

    private func roundTripped(_ details: ListDetails) throws -> ListDetails {
        let data = try JSONEncoder().encode(ListIconPayload(details: details))
        let json = String(data: data, encoding: .utf8)!
        return try JSONDecoder().decode(ListDetailsRow.self, from: Data("""
        {"name": "\(details.name)", "description": "", "visibility": "private", "icon": \(json)}
        """.utf8)).listDetails
    }

    func testRoundTripsASymbolIconAndItsColours() throws {
        let details = ListDetails(name: "Food", icon: .symbol(name: "fork.knife"), cardColor: .red, fontColor: .white)

        XCTAssertEqual(try roundTripped(details), details)
    }

    func testRoundTripsAPhotoIconAndItsColours() throws {
        let details = ListDetails(name: "Hikes", icon: .photo(PhotoID()), cardColor: .teal, fontColor: .black)

        XCTAssertEqual(try roundTripped(details), details)
    }

    func testRoundTripsAnyHexColourNotJustThePresets() throws {
        let details = ListDetails(
            name: "Wine",
            cardColor: ListColor(hex: "#3a1f5d")!,
            fontColor: ListColor(hex: "F2E8CF")!
        )

        let read = try roundTripped(details)

        XCTAssertEqual(read.cardColor.hex, "#3A1F5D")
        XCTAssertEqual(read.fontColor.hex, "#F2E8CF")
    }

    func testAListWithColoursButNoImageStoresColoursAlone() throws {
        let details = ListDetails(name: "Wine", cardColor: .purple)

        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(ListIconPayload(details: details))
        ) as! [String: Any]

        XCTAssertEqual(encoded["kind"] as? String, "none")
        XCTAssertNil(try roundTripped(details).icon)
        XCTAssertEqual(try roundTripped(details).cardColor, .purple)
    }

    func testAListWithNoImageAndTheDefaultColoursStoresNoIcon() {
        XCTAssertNil(ListIconPayload(details: ListDetails(name: "Plain")))
    }

    func testReadsASymbolSavedWithPresetNamesAsItsColours() throws {
        // Before free colours, a symbol's colours were preset names: the symbol's own colour is
        // the List's font colour, and its background the card's.
        let payload = try JSONDecoder().decode(ListIconPayload.self, from: Data("""
        {"kind": "symbol", "name": "fork.knife", "icon_color": "white", "background_color": "orange"}
        """.utf8))

        XCTAssertEqual(payload.listIcon, .symbol(name: "fork.knife"))
        XCTAssertEqual(payload.fontColor, .white)
        XCTAssertEqual(payload.cardColor.hex, "#CCB05C")
    }

    /// Editing a List without touching its colours writes back exactly what was stored, a font
    /// colour nothing draws any more included.
    func testSavingWritesUntouchedColoursBackAsTheyWereStored() throws {
        for (card, font) in [("orange", "white"), ("#94cc5c", "#f2e8cf"), ("white", "red")] {
            let row = try JSONDecoder().decode(ListDetailsRow.self, from: Data("""
            {"name": "Food", "description": "", "visibility": "private",
             "icon": {"kind": "symbol", "name": "fork.knife", "icon_color": "\(font)", "background_color": "\(card)"}}
            """.utf8))

            let saved = ListIconPayload(details: row.listDetails)

            XCTAssertEqual(saved?.backgroundColor, card)
            XCTAssertEqual(saved?.iconColor, font)
        }
    }

    func testRoundTripsASecondColour() throws {
        let details = ListDetails(name: "Food", icon: .symbol(name: "fork.knife"), cardColor: .red, secondColor: .teal)

        XCTAssertEqual(try roundTripped(details).secondColor, .teal)
        XCTAssertEqual(ListIconPayload(details: details)?.storedSecondColor, "#5FD9D0")
    }

    /// Automatic stores no key at all, so a List nobody gives one is stored exactly as before.
    func testAnAutomaticSecondColourStoresNoKey() throws {
        let details = ListDetails(name: "Food", icon: .symbol(name: "fork.knife"), cardColor: .red)

        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(ListIconPayload(details: details))
        ) as! [String: Any]

        XCTAssertFalse(encoded.keys.contains("second_color"))
        XCTAssertNil(try roundTripped(details).secondColor)
    }

    /// A second colour alone, on a white card with no image, is still something to store.
    func testASecondColourAloneIsStored() throws {
        let details = ListDetails(name: "Food", secondColor: .pink)

        XCTAssertEqual(ListIconPayload(details: details)?.kind, "none")
        XCTAssertEqual(try roundTripped(details).secondColor, .pink)
    }

    func testAChosenPresetIsStoredAsItsHex() {
        XCTAssertEqual(ListIconPayload(details: ListDetails(name: "Food", cardColor: .orange))?.backgroundColor, "#FFA64D")
    }

    func testReadsAPhotoIconSavedBeforeColoursAsAWhiteCardWithBlackText() throws {
        let payload = try JSONDecoder().decode(ListIconPayload.self, from: Data("""
        {"kind": "photo", "photo_id": "0f8fad5b-d9cb-469f-a165-70867728950e"}
        """.utf8))

        XCTAssertEqual(payload.cardColor, .white)
        XCTAssertEqual(payload.fontColor, .black)
    }

    func testWritesAPhotoIconAsAReferenceToItsObjectNotItsBytes() throws {
        // #105: the bytes live in the `photo` bucket under this id; the row only names them, in
        // the lowercase spelling Storage's policies match against.
        let photoID = PhotoID(rawValue: UUID(uuidString: "0F8FAD5B-D9CB-469F-A165-70867728950E")!)

        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(ListIconPayload(details: ListDetails(name: "Hikes", icon: .photo(photoID))))
        ) as! [String: Any]

        XCTAssertEqual(encoded["kind"] as? String, "photo")
        XCTAssertEqual(encoded["photo_id"] as? String, "0f8fad5b-d9cb-469f-a165-70867728950e")
        XCTAssertNil(encoded["jpeg_base64"])
    }

    func testReadsAPhotoIconWithNoUsablePhotoIDAsNoIcon() throws {
        let payload = try JSONDecoder().decode(ListIconPayload.self, from: Data("""
        {"kind": "photo", "photo_id": "not-a-uuid"}
        """.utf8))

        XCTAssertNil(payload.listIcon)
    }

    func testReadsAnUndecodableIconAsNoIconRatherThanFailing() throws {
        // An icon is purely decorative, so an unknown kind or a colour this build doesn't have is
        // never worth blocking an edit over.
        let row = try JSONDecoder().decode(ListDetailsRow.self, from: Data("""
        {"name": "Restaurants", "description": "", "visibility": "public",
         "icon": {"kind": "hologram", "name": null, "icon_color": null,
                  "background_color": null, "photo_id": null}}
        """.utf8))

        XCTAssertNil(row.listDetails.icon)
        XCTAssertEqual(row.listDetails.name, "Restaurants")
        XCTAssertEqual(row.listDetails.visibility, .public)
    }

    func testWritesAClearedIconAsAnExplicitNull() throws {
        // Synthesized `Encodable` would omit a nil optional entirely, which PostgREST reads as
        // "leave this column alone" — so an icon the owner just removed would stay put.
        let update = ListDetailsUpdate(details: ListDetails(name: "Restaurants", icon: nil))

        let encoded = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(update),
            options: [.fragmentsAllowed]
        ) as! [String: Any]
        XCTAssertTrue(encoded.keys.contains("icon"))
        XCTAssertTrue(encoded["icon"] is NSNull)
    }

    func testWritesOnlyTheListIdentityColumns() throws {
        let update = ListDetailsUpdate(details: ListDetails(name: "Restaurants"))

        // ADR-0008: a List-identity save must not reach anything Schema-related, Rating included.
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(update)) as! [String: Any]
        XCTAssertEqual(Set(encoded.keys), ["name", "description", "icon", "visibility", "writing_style"])
    }

    func testWritesTheWritingStyleWithTheRestOfTheListsIdentity() throws {
        let update = ListDetailsUpdate(details: ListDetails(name: "Journal", writingStyle: .writtenUp))

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(update)) as! [String: Any]
        XCTAssertEqual(encoded["writing_style"] as? String, "written_up")
    }

    func testReadsTheWritingStyle() throws {
        let row = try JSONDecoder().decode(ListDetailsRow.self, from: Data("""
        {"name": "Journal", "description": "", "visibility": "private", "icon": null,
         "writing_style": "written_up"}
        """.utf8))

        XCTAssertEqual(row.listDetails.writingStyle, .writtenUp)
    }

    func testReadsAMissingOrUnknownWritingStyleAsJustTheFacts() throws {
        // The sharing and Profile functions return a List's identity without it, since nobody
        // reading those needs it, and a newer backend could hold a style this build doesn't know.
        for extra in ["", #", "writing_style": "food_critic""#] {
            let row = try JSONDecoder().decode(ListDetailsRow.self, from: Data("""
            {"name": "Journal", "description": "", "visibility": "private", "icon": null\(extra)}
            """.utf8))

            XCTAssertEqual(row.listDetails.writingStyle, .justTheFacts)
        }
    }

    // MARK: - Error classification

    func testClassifiesAnythingWithoutTheListNotFoundSQLStateAsTheCallersOwnFailure() {
        XCTAssertEqual(
            SchemaRepositoryError.classify(URLError(.notConnectedToInternet), otherwise: .loadFailed),
            .loadFailed
        )
        XCTAssertEqual(
            SchemaRepositoryError.classify(URLError(.notConnectedToInternet), otherwise: .saveFailed),
            .saveFailed
        )
    }

    private func decodeSchema(_ json: String) throws -> LoadedSchema {
        try JSONDecoder().decode(LoadedSchema.self, from: Data(json.utf8))
    }

    func testAQuarantinedAccountsRejectionSaysSo() {
        let error = PostgrestError(code: "CT012", message: "this Account is in Quarantine")

        XCTAssertEqual(SchemaRepositoryError.classify(error, otherwise: .saveFailed), .accountQuarantined)
    }

    func testMakingAHeldListPublicSaysItIsHeld() {
        let error = PostgrestError(code: "CT013", message: "List is held Private")

        XCTAssertEqual(SchemaRepositoryError.classify(error, otherwise: .saveFailed), .listHeldPrivate)
    }

    func testARejectionDuringAccountDeletionSaysSo() {
        let error = PostgrestError(code: "CT016", message: "this Account is being deleted")

        XCTAssertEqual(SchemaRepositoryError.classify(error, otherwise: .saveFailed), .accountBeingDeleted)
    }
}
