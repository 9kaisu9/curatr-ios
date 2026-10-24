import XCTest
@testable import Curatr

final class VoiceEntrySampleTests: XCTestCase {
    func testAListWithNothingButANameStillGetsASentence() {
        let schema = SchemaDraft(ratingEnabled: false)

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one")
    }

    func testSaysTheRatingAndPlaceOnlyWhenTheListUsesThem() {
        XCTAssertEqual(VoiceEntrySample(schema: SchemaDraft(ratingEnabled: true)).sentence, "This one, 8 out of 10")
        XCTAssertEqual(
            VoiceEntrySample(schema: SchemaDraft(ratingEnabled: true, placesEnabled: true)).sentence,
            "This one, 8 out of 10, near the station"
        )
    }

    func testASelectFieldSaysItsFirstLiveOption() {
        let schema = schema(fields: [
            FieldDraft(name: "Cuisine", type: .singleSelect, options: [
                FieldOptionDraft(name: "Thai", retired: true),
                FieldOptionDraft(name: "Vietnamese"),
                FieldOptionDraft(name: "Italian"),
            ], position: 0),
            FieldDraft(name: "Good for", type: .multiSelect, options: [FieldOptionDraft(name: "Groups")], position: 1),
        ])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, Vietnamese, Groups")
    }

    func testANumberStaysInsideItsBounds() {
        let schema = schema(fields: [
            FieldDraft(name: "Hours slept", type: .number, lowerBound: 0, upperBound: 24, position: 0),
            FieldDraft(name: "Year", type: .number, lowerBound: 1990, upperBound: 2000, position: 1),
            FieldDraft(name: "Price", type: .number, position: 2),
        ])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, hours slept 7, year 1993, price 12")
    }

    func testARangeInTheNameIsntSaid() {
        let schema = schema(fields: [FieldDraft(name: "Heat (1–10)", type: .number, lowerBound: 1, upperBound: 10, position: 0)])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, heat 4")
    }

    func testAPercentageIsSaidAsOne() {
        let schema = schema(fields: [FieldDraft(name: "Cocoa %", type: .number, lowerBound: 0, upperBound: 100, position: 0)])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, cocoa 30%")
    }

    func testAnUnboundedNumberNeverLandsOutsideAOneSidedBound() {
        let schema = schema(fields: [FieldDraft(name: "Floors", type: .number, lowerBound: 50, position: 0)])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, floors 50")
    }

    func testAYesNoFieldIsSaidAsItsName() {
        let schema = schema(fields: [FieldDraft(name: "Would go back", type: .boolean, position: 0)])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, would go back")
    }

    func testADateIsSaidAsYesterdayOnlyOnce() {
        let schema = schema(fields: [
            FieldDraft(name: "Visited", type: .date, position: 0),
            FieldDraft(name: "Booked", type: .date, position: 1),
        ])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, yesterday")
    }

    /// Photos can't be spoken, and Text has no sensible stand-in that would read as speech.
    func testPhotoAndTextFieldsAreLeftOut() {
        let schema = schema(fields: [
            FieldDraft(name: "Photos", type: .photo, position: 0),
            FieldDraft(name: "What I had", type: .text, position: 1),
        ])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one")
    }

    func testStopsAfterFourThingsSoItReadsLikeSpeech() {
        let schema = SchemaDraft(
            fields: [
                FieldDraft(name: "Cuisine", type: .singleSelect, options: [FieldOptionDraft(name: "Italian")], position: 0),
                FieldDraft(name: "Price", type: .singleSelect, options: [FieldOptionDraft(name: "€€")], position: 1),
                FieldDraft(name: "Would go back", type: .boolean, position: 2),
            ],
            ratingEnabled: true,
            placesEnabled: true
        )

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, 8 out of 10, near the station, Italian, €€")
    }

    func testFollowsSchemaOrder() {
        let schema = schema(fields: [
            FieldDraft(name: "Free", type: .boolean, position: 0),
            FieldDraft(name: "Cleanliness", type: .singleSelect, options: [FieldOptionDraft(name: "Spotless")], position: 1),
        ])

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, "This one, free, Spotless")
    }

    func testEveryStarterGetsASentenceBeyondItsName() {
        for starter in Starter.all {
            XCTAssertNotEqual(VoiceEntrySample(schema: starter.schema).sentence, "This one", starter.name)
        }
    }

    func testTheSameSchemaAlwaysGivesTheSameSentence() {
        let schema = Starter.all[1].schema

        XCTAssertEqual(VoiceEntrySample(schema: schema).sentence, VoiceEntrySample(schema: schema).sentence)
    }

    private func schema(fields: [FieldDraft]) -> SchemaDraft {
        SchemaDraft(fields: fields, ratingEnabled: false)
    }
}
