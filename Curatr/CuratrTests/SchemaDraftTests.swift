import XCTest
@testable import Curatr

final class SchemaDraftTests: XCTestCase {
    func testAddFieldAppendsAtTheEnd() {
        var draft = SchemaDraft()

        let id = draft.addField(type: .text)

        XCTAssertEqual(draft.fields.count, 1)
        XCTAssertEqual(draft.fields[0].id, id)
        XCTAssertEqual(draft.fields[0].type, .text)
        XCTAssertEqual(draft.fields[0].position, 0)
    }

    func testUpdateFieldRenamesIt() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]

        field.name = "Cuisine"
        draft.updateField(field)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.name, "Cuisine")
    }

    func testUpdateFieldTogglesRequired() {
        var draft = SchemaDraft()
        draft.addField(type: .text)
        var field = draft.fields[0]
        XCTAssertFalse(field.isRequired)

        field.isRequired = true
        draft.updateField(field)

        XCTAssertTrue(draft.fields[0].isRequired)
    }

    func testUpdateFieldNeverBlocksRequiringAFieldWithNoMissingValues() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.missingCount = 0

        field.isRequired = true
        draft.updateField(field)

        XCTAssertTrue(draft.fields.first(where: { $0.id == id })?.isRequired ?? false)
    }

    func testUpdateFieldNeverBlocksRequiringAFieldWithMissingValues() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.missingCount = 5

        field.isRequired = true
        draft.updateField(field)

        XCTAssertTrue(draft.fields.first(where: { $0.id == id })?.isRequired ?? false)
    }

    func testDeleteFieldRemovesItAndRenumbersPositions() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        let thirdID = draft.addField(type: .text)

        draft.deleteField(secondID)

        XCTAssertEqual(draft.fields.map(\.id), [firstID, thirdID])
        XCTAssertEqual(draft.fields.map(\.position), [0, 1])
    }

    func testMoveFieldRenumbersPositions() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        let thirdID = draft.addField(type: .text)

        draft.moveField(from: 2, to: 0)

        XCTAssertEqual(draft.fields.map(\.id), [thirdID, firstID, secondID])
        XCTAssertEqual(draft.fields.map(\.position), [0, 1, 2])
    }

    func testMoveFieldToPlaceOfAnEarlierFieldLandsBeforeIt() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        let thirdID = draft.addField(type: .text)

        draft.moveField(thirdID, toPlaceOf: secondID)

        XCTAssertEqual(draft.fields.map(\.id), [firstID, thirdID, secondID])
        XCTAssertEqual(draft.fields.map(\.position), [0, 1, 2])
    }

    func testMoveFieldToPlaceOfALaterFieldLandsAfterIt() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        let thirdID = draft.addField(type: .text)

        draft.moveField(firstID, toPlaceOf: thirdID)

        XCTAssertEqual(draft.fields.map(\.id), [secondID, thirdID, firstID])
        XCTAssertEqual(draft.fields.map(\.position), [0, 1, 2])
    }

    func testMoveFieldToPlaceOfKeepsTheFieldsOwnEdits() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        var field = draft.fields[1]
        field.name = "Neighbourhood"
        draft.updateField(field)

        draft.moveField(secondID, toPlaceOf: firstID)

        XCTAssertEqual(draft.fields.first?.id, secondID)
        XCTAssertEqual(draft.fields.first?.name, "Neighbourhood")
    }

    func testMoveFieldToPlaceOfAnUnknownFieldIsANoOp() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        let secondID = draft.addField(type: .text)
        let before = draft

        XCTAssertFalse(draft.moveField(firstID, toPlaceOf: UUID()))
        XCTAssertFalse(draft.moveField(UUID(), toPlaceOf: secondID))
        XCTAssertEqual(draft, before)
    }

    func testMoveFieldToPlaceOfItselfLeavesTheOrderAlone() {
        var draft = SchemaDraft()
        let firstID = draft.addField(type: .text)
        draft.addField(type: .text)
        let before = draft

        draft.moveField(firstID, toPlaceOf: firstID)

        XCTAssertEqual(draft, before)
    }

    func testValidateBlocksABlankFieldName() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)

        XCTAssertEqual(draft.validate(), [.blankFieldName(fieldID: id)])

        var field = draft.fields[0]
        field.name = "Cuisine"
        draft.updateField(field)

        XCTAssertTrue(draft.validate().isEmpty)
    }

    func testValidateTreatsWhitespaceOnlyNameAsBlank() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.name = "   "
        draft.updateField(field)

        XCTAssertEqual(draft.validate(), [.blankFieldName(fieldID: id)])
    }

    func testUpdateFieldChangesTypeThroughEveryCase() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)

        for type in FieldType.allCases {
            var field = draft.fields[0]
            field.type = type
            draft.updateField(field)

            XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.type, type)
        }
    }

    func testNumberBoundsRoundTripThroughSchemaDraft() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .number)

        var field = draft.fields[0]
        field.lowerBound = 1
        field.upperBound = 50
        draft.updateField(field)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.lowerBound, 1)
        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.upperBound, 50)
    }

    func testNumberBoundsCanBothBeLeftBlank() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .number)

        XCTAssertNil(draft.fields[0].lowerBound)
        XCTAssertNil(draft.fields[0].upperBound)

        var field = draft.fields[0]
        field.lowerBound = 10
        draft.updateField(field)
        field = draft.fields[0]
        field.lowerBound = nil
        draft.updateField(field)

        XCTAssertNil(draft.fields.first(where: { $0.id == id })?.lowerBound)
        XCTAssertNil(draft.fields.first(where: { $0.id == id })?.upperBound)
    }

    func testAddingAndRemovingOptions() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .singleSelect)

        var field = draft.fields[0]
        let firstOption = FieldOptionDraft(name: "Italian")
        let secondOption = FieldOptionDraft(name: "Thai")
        field.options = [firstOption, secondOption]
        draft.updateField(field)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.options.map(\.name), ["Italian", "Thai"])

        field = draft.fields[0]
        field.options.removeAll { $0.id == firstOption.id }
        draft.updateField(field)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.options, [secondOption])
    }

    func testValidateBlocksASelectFieldWithZeroLiveOptions() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        field.name = "Cuisine"
        draft.updateField(field)

        XCTAssertEqual(draft.validate(), [.noLiveOptions(fieldID: id)])

        field = draft.fields[0]
        field.options = [FieldOptionDraft(name: "Italian")]
        draft.updateField(field)

        XCTAssertTrue(draft.validate().isEmpty)
    }

    func testValidateBlocksAMultiSelectFieldWhereEveryOptionIsRetired() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .multiSelect)
        var field = draft.fields[0]
        field.name = "Tags"
        field.options = [FieldOptionDraft(name: "Spicy", retired: true)]
        draft.updateField(field)

        XCTAssertEqual(draft.validate(), [.noLiveOptions(fieldID: id)])
    }

    func testValidateDoesNotApplyTheOptionsRuleToNonSelectTypes() {
        var draft = SchemaDraft()
        draft.addField(type: .text)
        var field = draft.fields[0]
        field.name = "Notes"
        draft.updateField(field)

        XCTAssertTrue(draft.validate().isEmpty)
    }

    func testRatingIsOnAndNotRequiredByDefault() {
        let draft = SchemaDraft()

        XCTAssertTrue(draft.ratingEnabled)
        XCTAssertFalse(draft.ratingRequired)
    }

    func testSetRatingEnabledTogglesIt() {
        var draft = SchemaDraft()

        draft.setRatingEnabled(false)

        XCTAssertFalse(draft.ratingEnabled)

        draft.setRatingEnabled(true)

        XCTAssertTrue(draft.ratingEnabled)
    }

    func testSetRatingRequiredTogglesIt() {
        var draft = SchemaDraft()

        draft.setRatingRequired(true)

        XCTAssertTrue(draft.ratingRequired)

        draft.setRatingRequired(false)

        XCTAssertFalse(draft.ratingRequired)
    }

    func testDisablingRatingClearsRatingRequired() {
        var draft = SchemaDraft()
        draft.setRatingRequired(true)
        XCTAssertTrue(draft.ratingRequired)

        draft.setRatingEnabled(false)

        XCTAssertFalse(draft.ratingEnabled)
        XCTAssertFalse(draft.ratingRequired)
    }

    func testSetRatingRequiredIsANoOpWhileRatingIsOff() {
        var draft = SchemaDraft()
        draft.setRatingEnabled(false)

        draft.setRatingRequired(true)

        XCTAssertFalse(draft.ratingRequired)
    }

    // MARK: Type lock

    func testUpdateFieldRejectsEveryTypeChangeOnceFieldHasValues() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.hasValues = true
        draft.updateField(field)

        for type in FieldType.allCases where type != .text {
            var attempt = draft.fields[0]
            attempt.type = type
            draft.updateField(attempt)

            XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.type, .text)
        }
    }

    func testUpdateFieldStillAppliesOtherChangesWhenTypeChangeIsRejected() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.hasValues = true
        draft.updateField(field)

        field = draft.fields[0]
        field.name = "Author"
        field.type = .number
        field.isRequired = true
        draft.updateField(field)

        let updated = draft.fields.first(where: { $0.id == id })
        XCTAssertEqual(updated?.type, .text)
        XCTAssertEqual(updated?.name, "Author")
        XCTAssertTrue(updated?.isRequired ?? false)
    }

    func testUpdateFieldAllowsTypeChangesWhileFieldHasNoValues() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)

        var field = draft.fields[0]
        field.type = .number
        draft.updateField(field)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.type, .number)
    }

    func testWidenToMultiSelectChangesSingleSelectToMultiSelect() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        field.hasValues = true
        draft.updateField(field)

        draft.widenToMultiSelect(id)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.type, .multiSelect)
    }

    func testWidenToMultiSelectIsANoOpForNonSingleSelectFields() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.hasValues = true
        draft.updateField(field)

        draft.widenToMultiSelect(id)

        XCTAssertEqual(draft.fields.first(where: { $0.id == id })?.type, .text)
    }

    // MARK: Field delete + bounds narrowing (ticket #44)

    func testDeleteFieldWithNoValuesRemovesItOutrightWithNoResidualState() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        XCTAssertFalse(draft.fields[0].hasValues)

        draft.deleteField(id)

        XCTAssertTrue(draft.fields.isEmpty)
    }

    func testDeleteFieldWithValuesRemovesItOutrightWithNoResidualState() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .text)
        var field = draft.fields[0]
        field.hasValues = true
        draft.updateField(field)

        draft.deleteField(id)

        XCTAssertTrue(draft.fields.isEmpty)
    }

    // MARK: Option retire/restore/merge (ticket #45)

    func testNewlyAddedOptionIsNeverInUseAndDeletesOutrightWhenRemoved() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        let option = FieldOptionDraft(name: "Fiction")
        field.options = [option]
        draft.updateField(field)

        XCTAssertFalse(draft.fields.first(where: { $0.id == id })?.options.first?.inUse ?? true)

        field = draft.fields[0]
        field.options.removeAll { $0.id == option.id }
        draft.updateField(field)

        XCTAssertTrue(draft.fields.first(where: { $0.id == id })?.options.isEmpty ?? false)
    }

    func testRetireOptionSetsRetiredTrueAndKeepsItOnTheField() {
        var draft = SchemaDraft()
        let fieldID = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        let option = FieldOptionDraft(name: "Fiction", inUse: true)
        field.options = [option]
        draft.updateField(field)

        draft.retireOption(option.id)

        let updated = draft.fields.first(where: { $0.id == fieldID })?.options.first
        XCTAssertEqual(updated?.id, option.id)
        XCTAssertTrue(updated?.retired ?? false)
    }

    func testRetireOptionIsANoOpForAnUnknownID() {
        var draft = SchemaDraft()
        draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        field.options = [FieldOptionDraft(name: "Fiction", inUse: true)]
        draft.updateField(field)

        draft.retireOption(UUID())

        XCTAssertFalse(draft.fields[0].options[0].retired)
    }

    func testRestoreOptionUnretiresItWhenNoNameCollisionExists() {
        var draft = SchemaDraft()
        let fieldID = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        let option = FieldOptionDraft(name: "Fiction", retired: true, inUse: true)
        field.options = [option]
        draft.updateField(field)

        draft.restoreOption(option.id)

        let updated = draft.fields.first(where: { $0.id == fieldID })?.options.first
        XCTAssertEqual(updated?.id, option.id)
        XCTAssertFalse(updated?.retired ?? true)
    }

    func testRestoreOptionMergesWithALiveTwinAndDedupes() {
        var draft = SchemaDraft()
        let fieldID = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        let retiredOption = FieldOptionDraft(name: "Fiction", retired: true, inUse: true)
        let liveTwin = FieldOptionDraft(name: "Fiction", retired: false, inUse: false)
        field.options = [retiredOption, liveTwin]
        draft.updateField(field)

        draft.restoreOption(retiredOption.id)

        let options = draft.fields.first(where: { $0.id == fieldID })?.options ?? []
        XCTAssertEqual(options.map(\.name), ["Fiction"])
        XCTAssertEqual(options.first?.id, retiredOption.id)
        XCTAssertFalse(options.first?.retired ?? true)
        XCTAssertTrue(options.first?.inUse ?? false)
    }

    func testRestoreOptionMergeOnAMultiSelectFieldDedupesTheDoubleHoldingCase() {
        var draft = SchemaDraft()
        let fieldID = draft.addField(type: .multiSelect)
        var field = draft.fields[0]
        let retiredOption = FieldOptionDraft(name: "Spicy", retired: true, inUse: true)
        let liveTwin = FieldOptionDraft(name: "Spicy", retired: false, inUse: true)
        field.options = [retiredOption, liveTwin]
        draft.updateField(field)

        draft.restoreOption(retiredOption.id)

        let options = draft.fields.first(where: { $0.id == fieldID })?.options ?? []
        XCTAssertEqual(options.count, 1)
        XCTAssertEqual(options.first?.id, retiredOption.id)
        XCTAssertTrue(options.first?.inUse ?? false)
    }

    func testRestoreOptionDoesNotMergeWithARetiredTwinOfTheSameName() {
        var draft = SchemaDraft()
        let fieldID = draft.addField(type: .singleSelect)
        var field = draft.fields[0]
        let retiredOption = FieldOptionDraft(name: "Fiction", retired: true, inUse: true)
        let otherRetiredOption = FieldOptionDraft(name: "Fiction", retired: true, inUse: false)
        field.options = [retiredOption, otherRetiredOption]
        draft.updateField(field)

        draft.restoreOption(retiredOption.id)

        let options = draft.fields.first(where: { $0.id == fieldID })?.options ?? []
        XCTAssertEqual(options.count, 2)
        XCTAssertTrue(options.contains { $0.id == otherRetiredOption.id && $0.retired })
    }

    func testNarrowingBoundsOnAFieldWithValuesNeverMutatesOrRejects() {
        var draft = SchemaDraft()
        let id = draft.addField(type: .number)
        var field = draft.fields[0]
        field.hasValues = true
        field.lowerBound = 0
        field.upperBound = 100
        draft.updateField(field)

        field = draft.fields[0]
        field.lowerBound = 40
        field.upperBound = 60
        draft.updateField(field)

        let updated = draft.fields.first(where: { $0.id == id })
        XCTAssertEqual(updated?.lowerBound, 40)
        XCTAssertEqual(updated?.upperBound, 60)
    }
}
