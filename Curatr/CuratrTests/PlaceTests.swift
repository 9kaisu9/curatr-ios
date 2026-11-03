import MapKit
import XCTest
@testable import Curatr

/// #134: a Place through the Schema's switch, an Entry's draft and stored forms, and the RPC payloads
/// that carry it. What the server does with those payloads is `supabase/tests/database/place.test.sql`.
final class PlaceTests: XCTestCase {
    private let padella = Place(
        latitude: 51.5055,
        longitude: -0.0904,
        name: "Padella",
        address: "6 Southwark St, London SE1 1TQ"
    )

    // MARK: - Schema

    func testANewListUsesNoPlaces() {
        XCTAssertFalse(SchemaDraft().placesEnabled)
    }

    func testSetPlacesEnabledTogglesIt() {
        var draft = SchemaDraft()
        draft.setPlacesEnabled(true)
        XCTAssertTrue(draft.placesEnabled)
        draft.setPlacesEnabled(false)
        XCTAssertFalse(draft.placesEnabled)
    }

    // MARK: - Required (#136)

    func testANewListDoesNotRequireAPlace() {
        XCTAssertFalse(SchemaDraft(placesEnabled: true).placesRequired)
    }

    func testRequiringAPlaceIsANoOpWhilePlacesAreOff() {
        var draft = SchemaDraft()
        draft.setPlacesRequired(true)
        XCTAssertFalse(draft.placesRequired)

        draft.setPlacesEnabled(true)
        draft.setPlacesRequired(true)
        XCTAssertTrue(draft.placesRequired)
    }

    func testTurningPlacesOffStopsRequiringThem() {
        var draft = SchemaDraft(placesEnabled: true)
        draft.setPlacesRequired(true)

        draft.setPlacesEnabled(false)

        XCTAssertFalse(draft.placesRequired)
    }

    func testANewEntryCantBeSavedWithoutARequiredPlace() {
        var schema = SchemaDraft(placesEnabled: true)
        schema.setPlacesRequired(true)
        var draft = EntryDraft(schema: schema)
        draft.setName("Padella")

        XCTAssertEqual(draft.validate(against: schema), [.missingPlace])

        draft.setPlace(padella)
        XCTAssertTrue(draft.validate(against: schema).isEmpty)
    }

    func testAPlaceThatIsntRequiredNeverBlocksSaving() {
        var draft = EntryDraft(schema: SchemaDraft(placesEnabled: true))
        draft.setName("Padella")

        XCTAssertTrue(draft.validate(against: SchemaDraft(placesEnabled: true)).isEmpty)
    }

    func testAnEntryRecordedBeforePlacesWereRequiredNeedsOneOnlyOnceEdited() {
        var schema = SchemaDraft(placesEnabled: true)
        schema.setPlacesRequired(true)
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, place: nil, fieldValues: [:])

        // Left as it is (ADR-0002), but an edit to it is held to the rule, as a required Rating's is.
        XCTAssertNil(entry.place)
        XCTAssertEqual(EntryDraft(entry: entry, schema: schema).validate(against: schema), [.missingPlace])
    }

    func testSendsAndReadsWhetherPlacesAreRequired() throws {
        let create = try encode(CreateListParams(
            listID: UUID(), name: "Restaurants", description: "", icon: nil, visibility: "private",
            ratingEnabled: true, ratingRequired: false, placesEnabled: true, placesRequired: true, writingStyle: "just_the_facts", fields: []
        ))
        XCTAssertEqual(create["p_places_required"] as? Bool, true)

        let save = try encode(SaveSchemaParams(
            listID: UUID(), ratingEnabled: true, ratingRequired: false, placesEnabled: true, placesRequired: true,
            fields: []
        ))
        XCTAssertEqual(save["p_places_required"] as? Bool, true)

        let loaded = try JSONDecoder().decode(LoadedSchema.self, from: Data("""
        {"rating_enabled": true, "rating_required": false, "places_enabled": true, "places_required": true,
         "fields": []}
        """.utf8))
        XCTAssertTrue(loaded.schemaDraft.placesRequired)

        let predatingRequired = try JSONDecoder().decode(LoadedSchema.self, from: Data("""
        {"rating_enabled": true, "rating_required": false, "places_enabled": true, "fields": []}
        """.utf8))
        XCTAssertFalse(predatingRequired.schemaDraft.placesRequired)
    }

    // MARK: - Draft and stored Entry

    func testABlankEntryCoversAPlaceOnlyWhenTheListUsesPlaces() {
        XCTAssertFalse(EntryDraft(schema: SchemaDraft()).coversPlace)
        XCTAssertTrue(EntryDraft(schema: SchemaDraft(placesEnabled: true)).coversPlace)
    }

    func testEditingAnEntryStartsFromItsPlace() {
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, place: padella, fieldValues: [:])

        let draft = EntryDraft(entry: entry, schema: SchemaDraft(placesEnabled: true))

        XCTAssertEqual(draft.place, padella)
        XCTAssertTrue(draft.coversPlace)
    }

    func testSavingAnEditReplacesThePlaceIncludingClearingIt() {
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, place: padella, fieldValues: [:])
        var draft = EntryDraft(entry: entry, schema: SchemaDraft(placesEnabled: true))
        let shoreditch = Place(latitude: 51.52, longitude: -0.08, name: "Padella Shoreditch", address: nil)

        draft.setPlace(shoreditch)
        XCTAssertEqual(entry.updated(with: draft).place, shoreditch)

        draft.setPlace(nil)
        XCTAssertNil(entry.updated(with: draft).place)
    }

    func testAnEditMadeWhilePlacesAreOffKeepsThePlace() {
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, place: padella, fieldValues: [:])
        let draft = EntryDraft(entry: entry, schema: SchemaDraft())

        XCTAssertEqual(entry.updated(with: draft).place, padella)
    }

    func testANewlySavedDraftKeepsItsPlace() {
        var draft = EntryDraft(schema: SchemaDraft(placesEnabled: true))
        draft.setName("Padella")
        draft.setPlace(padella)

        XCTAssertEqual(Entry(draft: draft).place, padella)
    }

    // MARK: - How a Place reads

    func testAPlaceIsTitledByItsNameThenItsAddress() {
        XCTAssertEqual(padella.title, "Padella")
        XCTAssertEqual(padella.subtitle, "6 Southwark St, London SE1 1TQ")

        let addressOnly = Place(latitude: 0, longitude: 0, name: nil, address: "1 High St")
        XCTAssertEqual(addressOnly.title, "1 High St")
        XCTAssertNil(addressOnly.subtitle)

        let pointOnly = Place(latitude: 0, longitude: 0, name: nil, address: nil)
        XCTAssertEqual(pointOnly.title, "Dropped spot")
        XCTAssertNil(pointOnly.subtitle)
    }

    // MARK: - From Apple's places

    func testSnapshotsAnApplePlacesPointNameAndAddress() {
        let mapItem = MKMapItem(
            location: CLLocation(latitude: 51.5055, longitude: -0.0904),
            address: MKAddress(fullAddress: "6 Southwark St, London SE1 1TQ, England", shortAddress: "6 Southwark St, London")
        )
        mapItem.name = "Padella"

        XCTAssertEqual(
            Place(mapItem: mapItem),
            Place(latitude: 51.5055, longitude: -0.0904, name: "Padella", address: "6 Southwark St, London")
        )
    }

    func testAnAddressResultIsAnAddressNotAPlaceNamedAfterIt() {
        let mapItem = MKMapItem(
            location: CLLocation(latitude: 51.5, longitude: -0.1),
            address: MKAddress(fullAddress: "1 High St, London, England", shortAddress: "1 High St, London")
        )
        mapItem.name = "1 High St"

        XCTAssertEqual(Place(mapItem: mapItem).title, "1 High St, London")
        XCTAssertNil(Place(mapItem: mapItem).name)
    }

    func testABlankNameOrAddressFromApplesPlacesIsNone() {
        let mapItem = MKMapItem(
            location: CLLocation(latitude: 51.5, longitude: -0.1),
            address: MKAddress(fullAddress: "1 High St, London", shortAddress: "")
        )
        mapItem.name = " "

        XCTAssertEqual(Place(mapItem: mapItem), Place(latitude: 51.5, longitude: -0.1, name: nil, address: "1 High St, London"))
    }

    // MARK: - Dropped as a pin

    func testAPinnedSpotTakesTheNameGivenItAndTheAddressFoundForIt() {
        XCTAssertEqual(
            Place(pinnedAt: CLLocationCoordinate2D(latitude: 51.53, longitude: -0.16), name: "  Grandma's bench ", address: "Primrose Hill, London"),
            Place(latitude: 51.53, longitude: -0.16, name: "Grandma's bench", address: "Primrose Hill, London")
        )
    }

    func testAPinnedSpotWithNoNameOrAddressIsJustAPoint() {
        let place = Place(pinnedAt: CLLocationCoordinate2D(latitude: 51.53, longitude: -0.16), name: "   ", address: nil)

        XCTAssertEqual(place, Place(latitude: 51.53, longitude: -0.16, name: nil, address: nil))
        XCTAssertEqual(place.title, "Dropped spot")
    }

    func testAPinnedSpotsNameIsCutToWhatTheServerAccepts() {
        let place = Place(pinnedAt: CLLocationCoordinate2D(latitude: 0, longitude: 0), name: String(repeating: "x", count: 250), address: nil)

        XCTAssertEqual(place.name?.count, 200)
    }

    // MARK: - Near you

    func testNearbyPlacesAreListedClosestFirstAndCapped() {
        let here = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let far = Place(latitude: 51.6, longitude: -0.1, name: "Far", address: nil)
        let near = Place(latitude: 51.5005, longitude: -0.1, name: "Near", address: nil)
        let middle = Place(latitude: 51.51, longitude: -0.1, name: "Middle", address: nil)

        XCTAssertEqual(Place.nearby([far, near, middle], to: here, limit: 2).map(\.name), ["Near", "Middle"])
    }

    func testNearbyPlacesLeaveOutRepeats() {
        let here = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let padella = Place(latitude: 51.5005, longitude: -0.1, name: "Padella", address: "6 Southwark St")

        XCTAssertEqual(Place.nearby([padella, padella], to: here, limit: 10), [padella])
    }

    // MARK: - Payloads

    func testSavingAnEntrySendsItsPlace() throws {
        var draft = EntryDraft(schema: SchemaDraft(placesEnabled: true))
        draft.setPlace(padella)

        let encoded = try encode(saveParams(draft))

        XCTAssertEqual(encoded["p_place"] as? [String: AnyHashable], [
            "latitude": 51.5055,
            "longitude": -0.0904,
            "name": "Padella",
            "address": "6 Southwark St, London SE1 1TQ",
        ])
    }

    func testSavingAnEntryWithoutAPlaceSendsNone() throws {
        let encoded = try encode(saveParams(EntryDraft(schema: SchemaDraft(placesEnabled: true))))

        XCTAssertTrue(encoded["p_place"] is NSNull)
    }

    func testAnEditSendsItsPlaceAnEmptyPlaceToClearOrNullToLeaveItAlone() throws {
        let entry = Entry(id: EntryID(), name: "Padella", rating: nil, place: padella, fieldValues: [:])
        var covered = EntryDraft(entry: entry, schema: SchemaDraft(placesEnabled: true))

        XCTAssertEqual(try encode(UpdateEntryParams(entry: covered))["p_place"] as? [String: AnyHashable], [
            "latitude": 51.5055,
            "longitude": -0.0904,
            "name": "Padella",
            "address": "6 Southwark St, London SE1 1TQ",
        ])

        covered.setPlace(nil)
        XCTAssertEqual(try encode(UpdateEntryParams(entry: covered))["p_place"] as? [String: AnyHashable], [:])

        let notCovered = EntryDraft(entry: entry, schema: SchemaDraft())
        XCTAssertTrue(try encode(UpdateEntryParams(entry: notCovered))["p_place"] is NSNull)
    }

    func testAPointOnlyPlaceSendsNoNameOrAddress() throws {
        var draft = EntryDraft(schema: SchemaDraft(placesEnabled: true))
        draft.setPlace(Place(latitude: 1, longitude: 2, name: nil, address: nil))

        let encoded = try encode(saveParams(draft))

        XCTAssertEqual(encoded["p_place"] as? [String: AnyHashable], ["latitude": 1.0, "longitude": 2.0])
    }

    func testReadsAnEntrysPlaceAndTreatsAMissingOneAsNone() throws {
        let withPlace = try JSONDecoder().decode(LoadedEntry.self, from: Data("""
        {"id": "\(UUID())", "name": "Padella", "rating": null, "values": [],
         "place": {"latitude": 51.5055, "longitude": -0.0904, "name": "Padella", "address": null}}
        """.utf8))
        XCTAssertEqual(withPlace.entry.place, Place(latitude: 51.5055, longitude: -0.0904, name: "Padella", address: nil))

        let predatingPlace = try JSONDecoder().decode(LoadedEntry.self, from: Data("""
        {"id": "\(UUID())", "name": "Padella", "rating": null, "values": []}
        """.utf8))
        XCTAssertNil(predatingPlace.entry.place)
    }

    func testSendsAndReadsTheSchemasPlacesSwitch() throws {
        let schema = SchemaDraft(placesEnabled: true)

        let create = try encode(CreateListParams(
            listID: UUID(), name: "Restaurants", description: "", icon: nil, visibility: "private",
            ratingEnabled: true, ratingRequired: false, placesEnabled: schema.placesEnabled, placesRequired: false, writingStyle: "just_the_facts", fields: []
        ))
        XCTAssertEqual(create["p_places_enabled"] as? Bool, true)

        let save = try encode(SaveSchemaParams(
            listID: UUID(), ratingEnabled: true, ratingRequired: false, placesEnabled: schema.placesEnabled, placesRequired: false, fields: []
        ))
        XCTAssertEqual(save["p_places_enabled"] as? Bool, true)

        let loaded = try JSONDecoder().decode(LoadedSchema.self, from: Data("""
        {"rating_enabled": true, "rating_required": false, "places_enabled": true, "fields": []}
        """.utf8))
        XCTAssertTrue(loaded.schemaDraft.placesEnabled)

        let predatingPlace = try JSONDecoder().decode(LoadedSchema.self, from: Data("""
        {"rating_enabled": true, "rating_required": false, "fields": []}
        """.utf8))
        XCTAssertFalse(predatingPlace.schemaDraft.placesEnabled)
    }

    private func saveParams(_ draft: EntryDraft) -> SaveEntryParams {
        SaveEntryParams(
            entryID: draft.id, listID: UUID(), name: draft.trimmedName, rating: nil, fieldValues: [], photos: [],
            place: draft.place, isFavorite: draft.isFavorite
        )
    }

    private func encode(_ value: some Encodable) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }

    func testGoogleMapsOpensThePlaceAtItsExactPoint() throws {
        let place = Place(latitude: 51.505, longitude: -0.0911, name: "Padella", address: "6 Southwark St")

        let url = try XCTUnwrap(URLComponents(url: place.googleMapsURL, resolvingAgainstBaseURL: false))

        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "www.google.com")
        XCTAssertEqual(url.path, "/maps/search/")
        XCTAssertEqual(url.queryItems, [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: "51.505,-0.0911")])
    }

}
