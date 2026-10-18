import XCTest
@testable import Curatr

/// Voice Entry proposing a Place (#139): extraction hears a place phrase, the app looks it up, and
/// the top match is proposed like any other value — or, with none, Place waits under "Add after".
final class VoiceEntryPlaceTests: XCTestCase {
    private let padella = Place(latitude: 51.5054, longitude: -0.0909, name: "Padella", address: "6 Southwark St")
    private let usesPlaces = SchemaDraft(ratingEnabled: false, placesEnabled: true)

    // MARK: Request and response

    func testRequestSchemaSaysWhetherTheListUsesPlaces() throws {
        XCTAssertTrue(ExtractRequestSchema(schema: usesPlaces).placesEnabled)
        XCTAssertFalse(ExtractRequestSchema(schema: SchemaDraft()).placesEnabled)

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ExtractRequestSchema(schema: usesPlaces)))
        XCTAssertEqual((json as? [String: Any])?["places_enabled"] as? Bool, true)
    }

    func testResponseCarriesThePlacePhrase() throws {
        let data = Data(#"{"name":"Padella","rating":null,"place":"Padella in Borough","field_values":{}}"#.utf8)

        XCTAssertEqual(try JSONDecoder().decode(ExtractResponse.self, from: data).place, "Padella in Borough")
    }

    func testResponseWithoutAPlaceKeyHasNone() throws {
        // What a function deployed before #139 answers.
        let data = Data(#"{"name":"Padella","rating":null,"field_values":{}}"#.utf8)

        XCTAssertNil(try JSONDecoder().decode(ExtractResponse.self, from: data).place)
    }

    // MARK: Resolving the phrase

    func testThePhraseIsLookedUpAndItsTopMatchProposed() async {
        let resolver = FakePlaceResolver(matches: ["Padella in Borough": padella])
        let response = ExtractResponse(name: "Padella", place: "Padella in Borough", fieldValues: [:])

        let place = await SupabaseEntryExtractor.proposedPlace(for: response, schema: usesPlaces, resolver: resolver)

        XCTAssertEqual(place, padella)
        let looked = await resolver.lookedUp
        XCTAssertEqual(looked, ["Padella in Borough"])
    }

    func testAPhraseWithNoMatchProposesNoPlace() async {
        let resolver = FakePlaceResolver(matches: [:])
        let response = ExtractResponse(name: nil, place: "somewhere nice", fieldValues: [:])

        let place = await SupabaseEntryExtractor.proposedPlace(for: response, schema: usesPlaces, resolver: resolver)

        XCTAssertNil(place)
    }

    func testNoOrABlankPhraseLooksNothingUp() async {
        let resolver = FakePlaceResolver(matches: ["": padella])

        for phrase in [nil, "  "] {
            let response = ExtractResponse(name: nil, place: phrase, fieldValues: [:])
            let place = await SupabaseEntryExtractor.proposedPlace(for: response, schema: usesPlaces, resolver: resolver)
            XCTAssertNil(place)
        }
        let looked = await resolver.lookedUp
        XCTAssertEqual(looked, [])
    }

    func testAListWithPlacesOffLooksNothingUp() async {
        let resolver = FakePlaceResolver(matches: ["Padella": padella])
        let response = ExtractResponse(name: nil, place: "Padella", fieldValues: [:])

        let place = await SupabaseEntryExtractor.proposedPlace(for: response, schema: SchemaDraft(), resolver: resolver)

        XCTAssertNil(place)
        let looked = await resolver.lookedUp
        XCTAssertEqual(looked, [])
    }

    func testTheResolvedPlaceIsProposedOnTheDraft() {
        let entry = SupabaseEntryExtractor.entryDraft(
            from: ExtractResponse(name: nil, fieldValues: [:]), schema: usesPlaces, place: padella
        )

        XCTAssertEqual(entry.place, padella)
        XCTAssertTrue(entry.placeWasProposedByVoice)
    }

    // MARK: The draft

    func testChangingAProposedPlaceMakesItTheUsersOwn() {
        var entry = EntryDraft(schema: usesPlaces)
        entry.setProposedPlace(padella)

        entry.setPlace(Place(latitude: 51.5, longitude: -0.1, name: "Bao", address: nil))

        XCTAssertFalse(entry.placeWasProposedByVoice)
    }

    func testClearingAProposedPlaceLeavesNone() {
        var entry = EntryDraft(schema: usesPlaces)
        entry.setProposedPlace(padella)

        entry.setPlace(nil)

        XCTAssertNil(entry.place)
        XCTAssertFalse(entry.placeWasProposedByVoice)
    }

    func testMergingTakesAProposedPlace() {
        var proposal = EntryDraft(schema: usesPlaces)
        proposal.setProposedPlace(padella)

        let merged = EntryDraft(schema: usesPlaces).merging(voiceProposal: proposal)

        XCTAssertEqual(merged.place, padella)
        XCTAssertTrue(merged.placeWasProposedByVoice)
    }

    func testMergingAProposalWithNoPlaceKeepsTheOneAlreadyPicked() {
        var form = EntryDraft(schema: usesPlaces)
        form.setPlace(padella)

        let merged = form.merging(voiceProposal: EntryDraft(schema: usesPlaces))

        XCTAssertEqual(merged.place, padella)
        XCTAssertFalse(merged.placeWasProposedByVoice)
    }

    func testARequiredPlaceLeftUnresolvedBlocksSaving() {
        let schema = SchemaDraft(placesEnabled: true, placesRequired: true)
        var entry = EntryDraft(schema: schema)
        entry.setProposedName("Padella")

        XCTAssertEqual(entry.validate(against: schema), [.missingPlace])
    }

    // MARK: The checklist

    func testTheChecklistAsksWherePlaceComesAfterRating() {
        let schema = SchemaDraft(
            fields: [FieldDraft(name: "Cuisine", type: .text, position: 0)],
            ratingEnabled: true,
            placesEnabled: true,
            placesRequired: true
        )

        let prompt = VoiceEntryPrompt(schema: schema)

        XCTAssertEqual(prompt.toCover.map(\.name), ["Name", "Rating", "Place", "Cuisine"])
        let place = prompt.toCover[2]
        XCTAssertEqual(place.id, .place)
        XCTAssertEqual(place.hint, "where it was")
        XCTAssertTrue(place.isRequired)
    }

    func testTheChecklistLeavesPlaceOutWhenTheListDoesNotUsePlaces() {
        let prompt = VoiceEntryPrompt(schema: SchemaDraft())

        XCTAssertFalse(prompt.toCover.contains { $0.id == .place })
        XCTAssertFalse(prompt.addAfter.contains { $0.id == .place })
    }

    func testAResolvedPlaceIsTickedWithItsTitle() {
        let prompt = VoiceEntryPrompt(schema: usesPlaces)
        var entry = EntryDraft(schema: usesPlaces)
        entry.setProposedPlace(padella)

        XCTAssertEqual(prompt.toCover(after: entry).map(\.id), [.name, .place])
        XCTAssertEqual(prompt.addAfter(after: entry).map(\.id), [])
        XCTAssertEqual(prompt.value(of: prompt.toCover[1], in: entry), "Padella")
    }

    func testAnUnresolvedPlaceMovesUnderAddAfterKeepingItsStar() {
        let schema = SchemaDraft(
            fields: [FieldDraft(name: "Menu", type: .photo, position: 0)],
            ratingEnabled: false,
            placesEnabled: true,
            placesRequired: true
        )
        let prompt = VoiceEntryPrompt(schema: schema)
        let entry = EntryDraft(schema: schema)

        XCTAssertEqual(prompt.toCover(after: entry).map(\.id), [.name])
        let addAfter = prompt.addAfter(after: entry)
        XCTAssertEqual(addAfter.map(\.name), ["Place", "Menu"])
        XCTAssertTrue(addAfter[0].isRequired)
    }
}

/// Answers each phrase with a scripted Place, and records what it was asked.
private actor FakePlaceResolver: PlaceResolver {
    private let matches: [String: Place]
    private(set) var lookedUp: [String] = []

    init(matches: [String: Place]) {
        self.matches = matches
    }

    func topMatch(for phrase: String) async -> Place? {
        lookedUp.append(phrase)
        return matches[phrase]
    }
}
