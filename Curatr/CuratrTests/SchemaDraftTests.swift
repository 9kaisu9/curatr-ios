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
}
