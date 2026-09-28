import XCTest
@testable import Curatr

final class FieldValueDraftTests: XCTestCase {
    func testInitDefaultsToNilValueAndNotProposed() {
        let draft = FieldValueDraft(fieldID: UUID())

        XCTAssertNil(draft.value)
        XCTAssertFalse(draft.wasProposedByVoice)
    }

    func testSetValueSetsTheValue() {
        var draft = FieldValueDraft(fieldID: UUID())

        draft.setValue(.text("Padella"))

        XCTAssertEqual(draft.value, .text("Padella"))
    }

    func testSetValueClearsWasProposedByVoice() {
        var draft = FieldValueDraft(fieldID: UUID())
        draft.setProposedValue(.text("Padella"))
        XCTAssertTrue(draft.wasProposedByVoice)

        draft.setValue(.text("Padella (fixed)"))

        XCTAssertFalse(draft.wasProposedByVoice)
    }

    func testSetValueClearsWasProposedByVoiceEvenWhenClearingToNil() {
        var draft = FieldValueDraft(fieldID: UUID())
        draft.setProposedValue(.number(4))

        draft.setValue(nil)

        XCTAssertNil(draft.value)
        XCTAssertFalse(draft.wasProposedByVoice)
    }

    func testSetProposedValueSetsTheValueAndFlagsItProposed() {
        var draft = FieldValueDraft(fieldID: UUID())

        draft.setProposedValue(.boolean(true))

        XCTAssertEqual(draft.value, .boolean(true))
        XCTAssertTrue(draft.wasProposedByVoice)
    }
}
