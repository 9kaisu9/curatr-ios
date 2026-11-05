import XCTest
@testable import Curatr

final class VoiceEntryPromptTests: XCTestCase {
    // MARK: - The Written up line

    private func writtenUpLineShows(
        _ style: WritingStyle,
        proposing value: FieldValue?,
        for type: FieldType
    ) -> Bool {
        let field = FieldDraft(name: "Field", type: type, position: 0)
        let schema = SchemaDraft(fields: [field], ratingEnabled: false)
        var proposal = EntryDraft(schema: schema)
        proposal.setProposedName("Padella")
        proposal.setProposedFieldValue(value, for: field.id)
        return VoiceEntryPrompt(schema: schema).wroteUpText(in: proposal, style: style)
    }

    func testTheWrittenUpLineShowsWhenATextValueCameBack() {
        XCTAssertTrue(writtenUpLineShows(.writtenUp, proposing: .text("It was loud."), for: .text))
    }

    func testTheWrittenUpLineStaysAwayOnJustTheFacts() {
        XCTAssertFalse(writtenUpLineShows(.justTheFacts, proposing: .text("It was loud."), for: .text))
    }

    func testTheWrittenUpLineStaysAwayWhenNoTextValueCameBack() {
        XCTAssertFalse(writtenUpLineShows(.writtenUp, proposing: nil, for: .text))
        XCTAssertFalse(writtenUpLineShows(.writtenUp, proposing: .text("  "), for: .text))
        XCTAssertFalse(writtenUpLineShows(.writtenUp, proposing: .number(8), for: .number))
    }

    // MARK: - The checklist

    func testNameAlwaysComesFirstAndIsRequired() {
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(ratingEnabled: false))

        XCTAssertEqual(prompt.toCover.map(\.summary), [.init(name: "Name", hint: nil, isRequired: true)])
    }

    func testRatingFollowsNameWhenTheListUsesRatings() {
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(ratingEnabled: true, ratingRequired: true))

        XCTAssertEqual(prompt.toCover.map(\.name), ["Name", "Rating"])
        XCTAssertEqual(prompt.toCover[1].summary, .init(name: "Rating", hint: "0 to 10", isRequired: true))
    }

    func testRatingIsLeftOutWhenTheListDoesNotUseRatings() {
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(ratingEnabled: false))

        XCTAssertFalse(prompt.toCover.contains { $0.name == "Rating" })
    }

    func testFieldsFollowInSchemaOrderCarryingTheirRequiredFlag() {
        let schema = SchemaDraft(
            fields: [
                FieldDraft(name: "Cuisine", type: .text, isRequired: true, position: 0),
                FieldDraft(name: "Visited", type: .date, position: 1),
            ],
            ratingEnabled: false
        )

        let prompt = VoiceEntryPrompt(schema: schema)

        XCTAssertEqual(
            prompt.toCover.dropFirst().map(\.summary),
            [
                .init(name: "Cuisine", hint: nil, isRequired: true),
                .init(name: "Visited", hint: nil, isRequired: false),
            ]
        )
    }

    func testUnnamedFieldFallsBackToItsDisplayName() {
        let schema = SchemaDraft(fields: [FieldDraft(type: .text, position: 0)], ratingEnabled: false)

        XCTAssertEqual(VoiceEntryPrompt(schema: schema).toCover.last?.name, "Field #1")
    }

    func testEachFieldCarriesItsFieldType() {
        let schema = SchemaDraft(
            fields: [
                FieldDraft(name: "Area", type: .singleSelect, position: 0),
                FieldDraft(name: "Menu", type: .photo, position: 1),
            ],
            ratingEnabled: false
        )

        let prompt = VoiceEntryPrompt(schema: schema)

        XCTAssertEqual(prompt.toCover.last?.type, .singleSelect)
        XCTAssertEqual(prompt.addAfter.last?.type, .photo)
    }

    func testNameRatingAndPlaceHaveNoFieldType() {
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(ratingEnabled: true, placesEnabled: true))

        XCTAssertEqual(prompt.toCover.map(\.name), ["Name", "Rating", "Place"])
        XCTAssertEqual(prompt.toCover.map(\.type), [nil, nil, nil])
    }

    func testAPlaceTheResultDidNotGetMovesToAddAfterWithNoFieldType() {
        let schema = SchemaDraft(ratingEnabled: false, placesEnabled: true)

        let moved = VoiceEntryPrompt(schema: schema).addAfter(after: EntryDraft(schema: schema))

        XCTAssertEqual(moved.map(\.name), ["Place"])
        XCTAssertEqual(moved.map(\.type), [nil])
    }

    func testBooleanFieldHasNoHintBecauseItsTypeSaysYesOrNo() {
        XCTAssertNil(hint(for: FieldDraft(name: "Vegan", type: .boolean, position: 0)))
    }

    func testNumberFieldHintsItsBounds() {
        XCTAssertEqual(
            hint(for: FieldDraft(name: "Spice", type: .number, lowerBound: 1, upperBound: 5, position: 0)),
            "1 to 5"
        )
        XCTAssertEqual(
            hint(for: FieldDraft(name: "Price", type: .number, lowerBound: 0, position: 0)),
            "at least 0"
        )
        XCTAssertEqual(
            hint(for: FieldDraft(name: "Wait", type: .number, upperBound: 60, position: 0)),
            "up to 60"
        )
        XCTAssertNil(hint(for: FieldDraft(name: "Calories", type: .number, position: 0)))
    }

    func testOnlyANumberFieldHintsItsBounds() {
        XCTAssertNil(hint(for: FieldDraft(name: "Notes", type: .text, lowerBound: 1, upperBound: 5, position: 0)))
    }

    func testSingleSelectFieldListsItsLiveNamedOptionsInsteadOfAHint() {
        let field = FieldDraft(
            name: "Area",
            type: .singleSelect,
            options: [
                FieldOptionDraft(name: "North"),
                FieldOptionDraft(name: "Old", retired: true),
                FieldOptionDraft(name: "  "),
                FieldOptionDraft(name: "South"),
            ],
            position: 0
        )

        XCTAssertEqual(options(for: field), ["North", "South"])
        XCTAssertNil(hint(for: field))
    }

    func testMultiSelectFieldListsItsLiveNamedOptionsInsteadOfAHint() {
        let field = FieldDraft(
            name: "Tags",
            type: .multiSelect,
            options: [FieldOptionDraft(name: "Cosy"), FieldOptionDraft(name: "Loud")],
            position: 0
        )

        XCTAssertEqual(options(for: field), ["Cosy", "Loud"])
        XCTAssertNil(hint(for: field))
    }

    func testSelectFieldWithNoLiveOptionsListsNone() {
        let field = FieldDraft(
            name: "Area",
            type: .singleSelect,
            options: [FieldOptionDraft(name: "Old", retired: true)],
            position: 0
        )

        XCTAssertEqual(options(for: field), [])
        XCTAssertNil(hint(for: field))
    }

    func testPhotoFieldsAreLeftOutOfWhatToCoverAndListedToAddAfter() {
        let schema = SchemaDraft(
            fields: [
                FieldDraft(name: "Menu", type: .photo, position: 0),
                FieldDraft(name: "Cuisine", type: .text, position: 1),
                FieldDraft(name: "Receipt", type: .photo, isRequired: true, position: 2),
            ],
            ratingEnabled: false
        )

        let prompt = VoiceEntryPrompt(schema: schema)

        XCTAssertEqual(prompt.toCover.map(\.name), ["Name", "Cuisine"])
        XCTAssertEqual(
            prompt.addAfter.map(\.summary),
            [
                .init(name: "Menu", hint: nil, isRequired: false),
                .init(name: "Receipt", hint: nil, isRequired: true),
            ]
        )
    }

    func testEachRowIsKeyedByWhatItStandsFor() {
        let field = FieldDraft(name: "Cuisine", type: .text, position: 0)
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(fields: [field], ratingEnabled: true))

        XCTAssertEqual(prompt.toCover.map(\.id), [.name, .rating, .field(field.id)])
    }

    func testValueReadsWhatTheEntryHoldsForEachRow() {
        let cuisine = FieldDraft(name: "Cuisine", type: .text, position: 0)
        let area = FieldDraft(
            name: "Area",
            type: .singleSelect,
            options: [FieldOptionDraft(name: "North"), FieldOptionDraft(name: "South")],
            position: 1
        )
        let schema = SchemaDraft(fields: [cuisine, area], ratingEnabled: true)
        var entry = EntryDraft(schema: schema)
        entry.setName("Padella")
        entry.setRating(8)
        entry.setFieldValue(.singleSelect(area.options[1].id), for: area.id)

        let prompt = VoiceEntryPrompt(schema: schema)

        XCTAssertEqual(
            prompt.toCover.map { prompt.value(of: $0, in: entry) },
            ["Padella", "8.0", nil, "South"]
        )
    }

    func testBlankNameHasNoValue() {
        var entry = EntryDraft()
        entry.setName("   ")
        let prompt = VoiceEntryPrompt(schema: SchemaDraft(ratingEnabled: false))

        XCTAssertNil(prompt.value(of: prompt.toCover[0], in: entry))
    }

    private func hint(for field: FieldDraft) -> String? {
        VoiceEntryPrompt(schema: SchemaDraft(fields: [field], ratingEnabled: false)).toCover.last?.hint
    }

    private func options(for field: FieldDraft) -> [String]? {
        VoiceEntryPrompt(schema: SchemaDraft(fields: [field], ratingEnabled: false)).toCover.last?.options
    }
}

private struct Summary: Equatable {
    let name: String
    let hint: String?
    let isRequired: Bool
}

private extension VoiceEntryPrompt.Item {
    var summary: Summary { Summary(name: name, hint: hint, isRequired: isRequired) }
}
