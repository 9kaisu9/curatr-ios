import XCTest
@testable import Curatr

final class VoiceEntryPromptTests: XCTestCase {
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

    func testBooleanFieldHintsYesOrNo() {
        XCTAssertEqual(hint(for: FieldDraft(name: "Vegan", type: .boolean, position: 0)), "Yes/No")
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

    func testSingleSelectFieldHintsItsLiveOptions() {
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

        XCTAssertEqual(hint(for: field), "one of North, South")
    }

    func testMultiSelectFieldHintsItsLiveOptions() {
        let field = FieldDraft(
            name: "Tags",
            type: .multiSelect,
            options: [FieldOptionDraft(name: "Cosy"), FieldOptionDraft(name: "Loud")],
            position: 0
        )

        XCTAssertEqual(hint(for: field), "any of Cosy, Loud")
    }

    func testSelectFieldWithNoLiveOptionsHasNoHint() {
        let field = FieldDraft(
            name: "Area",
            type: .singleSelect,
            options: [FieldOptionDraft(name: "Old", retired: true)],
            position: 0
        )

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
}

private struct Summary: Equatable {
    let name: String
    let hint: String?
    let isRequired: Bool
}

private extension VoiceEntryPrompt.Item {
    var summary: Summary { Summary(name: name, hint: hint, isRequired: isRequired) }
}
