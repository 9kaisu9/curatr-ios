import XCTest
@testable import Curatr

final class FieldDraftTests: XCTestCase {
    func testMissingValuesNoteIsNilWhenMissingCountIsZero() {
        let field = FieldDraft(name: "Author", type: .text, position: 0, missingCount: 0)

        XCTAssertNil(field.missingValuesNote)
    }

    func testMissingValuesNoteNamesTheFieldAndCountWhenSingular() {
        let field = FieldDraft(name: "Author", type: .text, position: 0, missingCount: 1)

        XCTAssertEqual(
            field.missingValuesNote,
            "1 Entry has no Author. They'll need one the next time they're edited."
        )
    }

    func testMissingValuesNoteNamesTheFieldAndCountWhenPlural() {
        let field = FieldDraft(name: "Author", type: .text, position: 0, missingCount: 3)

        XCTAssertEqual(
            field.missingValuesNote,
            "3 Entries have no Author. They'll need one the next time they're edited."
        )
    }

    func testMissingValuesNoteFallsBackToPositionalDisplayNameWhenUnnamed() {
        let field = FieldDraft(type: .text, position: 2, missingCount: 2)

        XCTAssertEqual(
            field.missingValuesNote,
            "2 Entries have no Field #3. They'll need one the next time they're edited."
        )
    }
}
