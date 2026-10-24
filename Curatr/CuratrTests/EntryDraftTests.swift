import XCTest
@testable import Curatr

final class EntryDraftTests: XCTestCase {
    func testInitFromSchemaCreatesOneUnsetFieldValuePerFieldInOrder() {
        var schema = SchemaDraft()
        let firstID = schema.addField(type: .text)
        let secondID = schema.addField(type: .number)

        let draft = EntryDraft(schema: schema)

        XCTAssertEqual(draft.fieldValues.map(\.fieldID), [firstID, secondID])
        XCTAssertTrue(draft.fieldValues.allSatisfy { $0.value == nil })
        XCTAssertEqual(draft.name, "")
        XCTAssertNil(draft.rating)
    }

    func testSetNameSetsTheName() {
        var draft = EntryDraft()

        draft.setName("Route 66 Steakhouse")

        XCTAssertEqual(draft.name, "Route 66 Steakhouse")
    }

    func testSetNameClearsNameWasProposedByVoice() {
        var draft = EntryDraft()
        draft.setProposedName("Padello")
        XCTAssertTrue(draft.nameWasProposedByVoice)

        draft.setName("Padella")

        XCTAssertFalse(draft.nameWasProposedByVoice)
    }

    func testSetProposedNameFlagsItProposed() {
        var draft = EntryDraft()

        draft.setProposedName("Padello")

        XCTAssertEqual(draft.name, "Padello")
        XCTAssertTrue(draft.nameWasProposedByVoice)
    }

    func testSetFieldValueClearsWasProposedByVoiceOnThatValueOnly() {
        var schema = SchemaDraft()
        let firstID = schema.addField(type: .text)
        let secondID = schema.addField(type: .text)
        var draft = EntryDraft(schema: schema)
        draft.setProposedFieldValue(.text("Fiction"), for: firstID)
        draft.setProposedFieldValue(.text("Also proposed"), for: secondID)

        draft.setFieldValue(.text("Corrected"), for: firstID)

        XCTAssertFalse(draft.fieldValue(for: firstID)?.wasProposedByVoice ?? true)
        XCTAssertTrue(draft.fieldValue(for: secondID)?.wasProposedByVoice ?? false)
    }

    func testSetFieldValueIsANoOpForAnUnknownFieldID() {
        var draft = EntryDraft()

        draft.setFieldValue(.text("Orphan"), for: FieldDraft.ID())

        XCTAssertTrue(draft.fieldValues.isEmpty)
    }

    // MARK: validate — Name

    func testValidateBlocksABlankName() {
        let draft = EntryDraft()

        XCTAssertEqual(draft.validate(against: SchemaDraft()), [.blankName])
    }

    func testValidateTreatsWhitespaceOnlyNameAsBlank() {
        var draft = EntryDraft()
        draft.setName("   ")

        XCTAssertEqual(draft.validate(against: SchemaDraft()), [.blankName])
    }

    func testValidatePassesWithATrimmedName() {
        var draft = EntryDraft()
        draft.setName("Route 66 Steakhouse")

        XCTAssertTrue(draft.validate(against: SchemaDraft()).isEmpty)
    }

    // MARK: validate — Rating

    func testValidateBlocksAMissingRatingWhenTheSchemaRequiresOne() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(true)
        schema.setRatingRequired(true)
        var draft = EntryDraft()
        draft.setName("Padella")

        XCTAssertEqual(draft.validate(against: schema), [.missingRating])
    }

    func testValidatePassesWhenRatingRequiredAndSet() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(true)
        schema.setRatingRequired(true)
        var draft = EntryDraft()
        draft.setName("Padella")
        draft.setRating(8.5)

        XCTAssertTrue(draft.validate(against: schema).isEmpty)
    }

    func testValidateNeverBlocksOnRatingWhenNotRequired() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(true)
        schema.setRatingRequired(false)
        var draft = EntryDraft()
        draft.setName("Padella")

        XCTAssertTrue(draft.validate(against: schema).isEmpty)
    }

    // MARK: validate — Required Fields

    func testValidateBlocksARequiredFieldWithNoValue() {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: .text)
        var field = schema.fields[0]
        field.isRequired = true
        schema.updateField(field)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella")

        XCTAssertEqual(draft.validate(against: schema), [.missingRequiredField(fieldID: fieldID)])
    }

    func testValidatePassesWhenARequiredFieldHasAValue() {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: .text)
        var field = schema.fields[0]
        field.isRequired = true
        schema.updateField(field)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella")
        draft.setFieldValue(.text("Great pasta"), for: fieldID)

        XCTAssertTrue(draft.validate(against: schema).isEmpty)
    }

    func testValidateNeverBlocksOnANonRequiredFieldWithNoValue() {
        var schema = SchemaDraft()
        schema.addField(type: .text)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella")

        XCTAssertTrue(draft.validate(against: schema).isEmpty)
    }

    func testValidateReportsEveryMissingRequiredFieldAtOnce() {
        var schema = SchemaDraft()
        let firstID = schema.addField(type: .text)
        var first = schema.fields[0]
        first.isRequired = true
        schema.updateField(first)
        let secondID = schema.addField(type: .number)
        var second = schema.fields[1]
        second.isRequired = true
        schema.updateField(second)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella")

        XCTAssertEqual(
            Set(draft.validate(against: schema)),
            Set([.missingRequiredField(fieldID: firstID), .missingRequiredField(fieldID: secondID)])
        )
    }

    // MARK: Voice parity — no separate validation path

    func testARequiredFieldStillMissingAfterVoiceIsBlockedTheSameWayAsTyped() {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: .text)
        var field = schema.fields[0]
        field.isRequired = true
        schema.updateField(field)

        var typed = EntryDraft(schema: schema)
        typed.setName("Padella")

        var proposed = EntryDraft(schema: schema)
        proposed.setProposedName("Padella")
        // Extraction found nothing to say for this Field, leaving it exactly as blank as if the
        // user had typed nothing — no separate "unmentioned" state.
        XCTAssertNil(proposed.fieldValue(for: fieldID)?.value)

        XCTAssertEqual(typed.validate(against: schema), proposed.validate(against: schema))
    }

    func testAHandBuiltEntryAndOneSimulatingExtractionValidateIdenticallyOnceValuesMatch() {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: .text)
        var field = schema.fields[0]
        field.isRequired = true
        schema.updateField(field)

        var typed = EntryDraft(schema: schema)
        typed.setName("Padella")
        typed.setFieldValue(.text("Great pasta"), for: fieldID)

        var fromExtraction = EntryDraft(schema: schema)
        fromExtraction.setProposedName("Padella")
        fromExtraction.setProposedFieldValue(.text("Great pasta"), for: fieldID)

        XCTAssertEqual(typed.validate(against: schema), fromExtraction.validate(against: schema))
        XCTAssertTrue(typed.validate(against: schema).isEmpty)
    }

    // MARK: Photos

    func testAPhotoFieldHoldsAtMostTenPhotos() {
        let existing = (0..<8).map { _ in PhotoID() }
        let added = (0..<4).map { _ in PhotoID() }

        let value = FieldValue.photos(existing, adding: added)

        XCTAssertEqual(value, .photo(existing + added.prefix(2)))
        XCTAssertEqual(FieldValue.maxPhotosPerField, 10)
    }

    func testRemovingAPhotoFieldsLastPhotoLeavesItEmptyRatherThanHoldingNothing() {
        let photo = PhotoID()

        XCTAssertNil(FieldValue.photos([photo], removing: photo))
        XCTAssertNil(FieldValue.photos([], adding: []))
    }

    func testRemovingOnePhotoKeepsTheRestInOrder() {
        let photos = [PhotoID(), PhotoID(), PhotoID()]

        XCTAssertEqual(FieldValue.photos(photos, removing: photos[1]), .photo([photos[0], photos[2]]))
    }

    func testAPhotoValueNamesItsPhotos() {
        let photos = [PhotoID(), PhotoID()]

        XCTAssertEqual(FieldValue.photo(photos).photoIDs, photos)
        XCTAssertNil(FieldValue.text("Pici").photoIDs)
    }

    func testMergingAVoiceProposalKeepsThePhotosAlreadyAttached() {
        var schema = SchemaDraft()
        let snapsID = schema.addField(type: .photo)
        let notesID = schema.addField(type: .text)
        var typed = EntryDraft(schema: schema)
        let mainPhoto = PhotoID()
        let snap = PhotoID()
        typed.setMainPhoto(mainPhoto)
        typed.setFieldValue(.photo([snap]), for: snapsID)
        var proposed = EntryDraft(schema: schema)
        proposed.setProposedName("Padella")
        proposed.setProposedFieldValue(.text("Pici"), for: notesID)

        let merged = typed.merging(voiceProposal: proposed)

        XCTAssertEqual(merged.id, typed.id)
        XCTAssertEqual(merged.name, "Padella")
        XCTAssertTrue(merged.nameWasProposedByVoice)
        XCTAssertEqual(merged.mainPhoto, mainPhoto)
        XCTAssertEqual(merged.fieldValue(for: snapsID)?.value, .photo([snap]))
        XCTAssertEqual(merged.fieldValue(for: notesID)?.value, .text("Pici"))
        XCTAssertTrue(merged.fieldValue(for: notesID)!.wasProposedByVoice)
    }

    func testMergingAVoiceProposalKeepsWhatItLeftBlank() {
        var schema = SchemaDraft(ratingEnabled: true)
        let notesID = schema.addField(type: .text)
        var typed = EntryDraft(schema: schema)
        typed.setName("Padella")
        typed.setRating(8)
        typed.setFieldValue(.text("Pici"), for: notesID)

        let merged = typed.merging(voiceProposal: EntryDraft(schema: schema))

        XCTAssertEqual(merged, typed)
    }

    func testMergingAVoiceProposalTakesACorrection() {
        var schema = SchemaDraft(ratingEnabled: true)
        let notesID = schema.addField(type: .text)
        var typed = EntryDraft(schema: schema)
        typed.setRating(8)
        typed.setFieldValue(.text("Pici"), for: notesID)
        var proposed = EntryDraft(schema: schema)
        proposed.setProposedRating(7)
        proposed.setProposedFieldValue(.text("Cacio e pepe"), for: notesID)

        let merged = typed.merging(voiceProposal: proposed)

        XCTAssertEqual(merged.rating, 7)
        XCTAssertTrue(merged.ratingWasProposedByVoice)
        XCTAssertEqual(merged.fieldValue(for: notesID)?.value, .text("Cacio e pepe"))
        XCTAssertTrue(merged.fieldValue(for: notesID)!.wasProposedByVoice)
    }

    func testMergingAVoiceProposalThatRepeatsATypedValueLeavesItTyped() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        var typed = EntryDraft(schema: schema)
        typed.setName("Padella")
        typed.setFieldValue(.text("Pici"), for: notesID)
        var proposed = EntryDraft(schema: schema)
        proposed.setProposedName("Padella")
        proposed.setProposedFieldValue(.text("Pici"), for: notesID)

        let merged = typed.merging(voiceProposal: proposed)

        XCTAssertFalse(merged.nameWasProposedByVoice)
        XCTAssertFalse(merged.fieldValue(for: notesID)!.wasProposedByVoice)
    }

    func testSetRatingClearsRatingWasProposedByVoice() {
        var draft = EntryDraft()
        draft.setProposedRating(6.5)
        XCTAssertTrue(draft.ratingWasProposedByVoice)

        draft.setRating(7)

        XCTAssertEqual(draft.rating, 7)
        XCTAssertFalse(draft.ratingWasProposedByVoice)
    }

    func testEveryPhotoADraftHoldsMainPhotoFirst() {
        var schema = SchemaDraft()
        let firstID = schema.addField(type: .photo)
        let secondID = schema.addField(type: .photo)
        var draft = EntryDraft(schema: schema)
        let photos = [PhotoID(), PhotoID(), PhotoID()]
        draft.setFieldValue(.photo([photos[1]]), for: firstID)
        draft.setFieldValue(.photo([photos[2]]), for: secondID)
        draft.setMainPhoto(photos[0])

        XCTAssertEqual(draft.photoIDs, photos)
    }

    // MARK: Favorite (#192)

    func testADraftOfAStoredEntryStartsWithItsMark() {
        let favorite = Entry(id: EntryID(), name: "Bao", rating: nil, isFavorite: true, fieldValues: [:])
        let plain = Entry(id: EntryID(), name: "Padella", rating: nil, fieldValues: [:])

        XCTAssertTrue(EntryDraft(entry: favorite, schema: SchemaDraft()).isFavorite)
        XCTAssertFalse(EntryDraft(entry: plain, schema: SchemaDraft()).isFavorite)
        XCTAssertFalse(EntryDraft(entry: favorite, schema: SchemaDraft()).favoriteWasProposedByVoice)
    }

    func testEveryListSupportsFavoritesAndANewDraftIsNotOne() {
        XCTAssertFalse(EntryDraft(schema: SchemaDraft()).isFavorite)
    }

    func testSetFavoriteClearsFavoriteWasProposedByVoice() {
        var draft = EntryDraft()
        draft.setProposedFavorite(true)
        XCTAssertTrue(draft.isFavorite)
        XCTAssertTrue(draft.favoriteWasProposedByVoice)

        draft.setFavorite(false)

        XCTAssertFalse(draft.isFavorite)
        XCTAssertFalse(draft.favoriteWasProposedByVoice)
    }

    func testMergingAVoiceProposalOfTheMarkLeavesItOut() {
        var proposed = EntryDraft()
        proposed.setProposedFavorite(true)

        let merged = EntryDraft().merging(voiceProposal: proposed)

        XCTAssertFalse(merged.isFavorite)
        XCTAssertFalse(merged.favoriteWasProposedByVoice)
    }

    func testAVoiceProposalThatSaysNothingOfTheMarkKeepsTheOneTyped() {
        var typed = EntryDraft()
        typed.setFavorite(true)

        let merged = typed.merging(voiceProposal: EntryDraft())

        XCTAssertTrue(merged.isFavorite)
        XCTAssertFalse(merged.favoriteWasProposedByVoice)
    }

    func testAMarkedDraftIsValidatedLikeAnyOther() {
        var draft = EntryDraft()
        draft.setFavorite(true)

        XCTAssertEqual(draft.validate(against: SchemaDraft()), [.blankName])
    }
}
