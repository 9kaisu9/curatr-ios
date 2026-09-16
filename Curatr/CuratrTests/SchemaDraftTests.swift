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
