import XCTest
@testable import Curatr

final class EntryTests: XCTestCase {
    func testEditingAnEntryStartsFromEveryValueItHoldsInSchemaOrder() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        let priceID = schema.addField(type: .number)
        let entry = Entry(
            id: EntryID(),
            name: "Padella",
            rating: 9.0,
            fieldValues: [priceID: .number(2), notesID: .text("Pici cacio e pepe")]
        )

        let draft = EntryDraft(entry: entry, schema: schema)

        XCTAssertEqual(draft.id, entry.id.rawValue)
        XCTAssertEqual(draft.name, "Padella")
        XCTAssertEqual(draft.rating, 9.0)
        XCTAssertEqual(draft.fieldValues.map(\.fieldID), [notesID, priceID])
        XCTAssertEqual(draft.fieldValues.map(\.value), [FieldValue.text("Pici cacio e pepe"), .number(2)])
        XCTAssertFalse(draft.nameWasProposedByVoice)
        XCTAssertTrue(draft.fieldValues.allSatisfy { !$0.wasProposedByVoice })
    }

    func testAnEntryRecordedBeforeAFieldBecameRequiredCannotBeSavedUntilItIsFilled() {
        var schema = SchemaDraft()
        let cuisineID = schema.addField(type: .text)
        var cuisine = schema.fields[0]
        cuisine.isRequired = true
        schema.updateField(cuisine)
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, fieldValues: [:])

        var draft = EntryDraft(entry: entry, schema: schema)
        XCTAssertEqual(draft.validate(against: schema), [.missingRequiredField(fieldID: cuisineID)])

        draft.setFieldValue(.text("Italian"), for: cuisineID)
        XCTAssertEqual(draft.validate(against: schema), [])
    }

    func testAStoredValueOutsideANumberFieldsCurrentBoundsIsNotFlagged() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        var price = schema.fields[0]
        price.lowerBound = 1
        price.upperBound = 4
        schema.updateField(price)
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, fieldValues: [priceID: .number(150)])

        let draft = EntryDraft(entry: entry, schema: schema)

        XCTAssertEqual(draft.fieldValue(for: priceID)?.value, .number(150))
        XCTAssertEqual(draft.validate(against: schema), [])
    }

    func testAValueForAFieldNoLongerInTheSchemaIsLeftOutOfTheDraft() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        let deletedFieldID = UUID()
        let entry = Entry(
            id: EntryID(),
            name: "Padella",
            rating: nil,
            fieldValues: [notesID: .text("Busy"), deletedFieldID: .boolean(true)]
        )

        let draft = EntryDraft(entry: entry, schema: schema)

        XCTAssertEqual(draft.fieldValues.map(\.fieldID), [notesID])
    }

    func testApplyingASavedDraftReplacesWhatItCoversAndKeepsEverythingElse() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        let priceID = schema.addField(type: .number)
        let fieldOutsideTheSchemaID = UUID()
        let entry = Entry(
            id: EntryID(),
            name: "Padella",
            rating: 9.0,
            fieldValues: [
                notesID: .text("Busy"),
                priceID: .number(2),
                fieldOutsideTheSchemaID: .boolean(true),
            ]
        )
        var draft = EntryDraft(entry: entry, schema: schema)
        draft.setName("  Padella Borough  ")
        draft.setRating(nil)
        draft.setFieldValue(nil, for: notesID)
        draft.setFieldValue(.number(3), for: priceID)

        let updated = entry.updated(with: draft)

        XCTAssertEqual(updated.id, entry.id)
        XCTAssertEqual(updated.name, "Padella Borough")
        XCTAssertNil(updated.rating)
        XCTAssertEqual(updated.fieldValues, [priceID: .number(3), fieldOutsideTheSchemaID: .boolean(true)])
    }

    func testANewlySavedDraftBecomesAnEntryWithOnlyTheValuesItHolds() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        let priceID = schema.addField(type: .number)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella ")
        draft.setRating(8.5)
        draft.setFieldValue(.number(2), for: priceID)

        let entry = Entry(draft: draft)

        XCTAssertEqual(entry.id, EntryID(rawValue: draft.id))
        XCTAssertEqual(entry.name, "Padella")
        XCTAssertEqual(entry.rating, 8.5)
        XCTAssertEqual(entry.fieldValues, [priceID: .number(2)])
        XCTAssertNil(entry.fieldValues[notesID])
    }

    // MARK: Photos

    func testEditingAnEntryStartsFromItsMainPhotoAndEveryPhotoItHolds() {
        var schema = SchemaDraft()
        let snapsID = schema.addField(type: .photo)
        let mainPhoto = PhotoID()
        let snaps = [PhotoID(), PhotoID()]
        let entry = Entry(
            id: EntryID(), name: "Padella", rating: nil, mainPhoto: mainPhoto, fieldValues: [snapsID: .photo(snaps)]
        )

        let draft = EntryDraft(entry: entry, schema: schema)

        XCTAssertEqual(draft.mainPhoto, mainPhoto)
        XCTAssertEqual(draft.fieldValue(for: snapsID)?.value, .photo(snaps))
    }

    func testSavingAnEditReplacesTheMainPhotoAndAPhotoFieldsPhotos() {
        var schema = SchemaDraft()
        let snapsID = schema.addField(type: .photo)
        let entry = Entry(
            id: EntryID(), name: "Padella", rating: nil, mainPhoto: PhotoID(), fieldValues: [snapsID: .photo([PhotoID()])]
        )
        var draft = EntryDraft(entry: entry, schema: schema)
        let added = PhotoID()
        draft.setMainPhoto(nil)
        draft.setFieldValue(.photo([added]), for: snapsID)

        let updated = entry.updated(with: draft)

        XCTAssertNil(updated.mainPhoto)
        XCTAssertEqual(updated.fieldValues[snapsID], .photo([added]))
    }

    func testANewlySavedDraftKeepsItsPhotos() {
        var schema = SchemaDraft()
        let snapsID = schema.addField(type: .photo)
        var draft = EntryDraft(schema: schema)
        let mainPhoto = PhotoID()
        let snap = PhotoID()
        draft.setName("Padella")
        draft.setMainPhoto(mainPhoto)
        draft.setFieldValue(.photo([snap]), for: snapsID)

        let entry = Entry(draft: draft)

        XCTAssertEqual(entry.mainPhoto, mainPhoto)
        XCTAssertEqual(entry.fieldValues[snapsID], .photo([snap]))
        XCTAssertEqual(entry.photoIDs, [mainPhoto, snap])
    }

    // MARK: Favorite (#192)

    func testSavingAnEditCarriesItsFavoriteMark() {
        let entry = Entry(id: EntryID(), name: "Bao", rating: 6, fieldValues: [:])
        var draft = EntryDraft(entry: entry, schema: SchemaDraft())

        draft.setFavorite(true)

        XCTAssertTrue(entry.updated(with: draft).isFavorite)
        draft.setFavorite(false)
        XCTAssertFalse(Entry(id: entry.id, name: "Bao", rating: 6, isFavorite: true, fieldValues: [:]).updated(with: draft).isFavorite)
    }

    func testANewDraftSavedAsAFavoriteBecomesOne() {
        var draft = EntryDraft()
        draft.setName("Bao")
        draft.setFavorite(true)

        XCTAssertTrue(Entry(draft: draft).isFavorite)
    }
}
