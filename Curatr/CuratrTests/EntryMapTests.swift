import MapKit
import XCTest
@testable import Curatr

/// #157: what one List's map shows for the Entries its query lets through.
final class EntryMapTests: XCTestCase {
    private let places = SchemaDraft(placesEnabled: true)

    func testEveryEntryWithAPlaceIsAPinAtThatPlace() {
        let padella = entry("Padella", place: spot(51.5054, -0.0907))
        let prufrock = entry("Prufrock", place: spot(51.5203, -0.1096))

        let map = EntryMap(entries: [padella, entry("No Place"), prufrock], schema: places)

        XCTAssertEqual(map.pins.map(\.entry), [padella, prufrock])
        XCTAssertEqual(map.pins.map(\.place), [padella.place, prufrock.place])
    }

    func testEntriesWithoutAPlaceAreCounted() {
        let map = EntryMap(entries: [entry("A"), entry("B", place: spot(51.5, -0.1)), entry("C"), entry("D")], schema: places)

        XCTAssertEqual(map.unplacedCount, 3)
        XCTAssertEqual(map.unplacedNotice, "3 Entries have no Place")
    }

    func testTheNoticeNamesASingleEntryInTheSingular() {
        let map = EntryMap(entries: [entry("A")], schema: places)

        XCTAssertEqual(map.unplacedNotice, "1 Entry has no Place")
    }

    func testThereIsNoNoticeWhenEveryEntryHasAPlace() {
        let map = EntryMap(entries: [entry("A", place: spot(51.5, -0.1))], schema: places)

        XCTAssertNil(map.unplacedNotice)
    }

    func testPlacesKeptFromBeforeTheyWereSwitchedOffShowNoPins() {
        let map = EntryMap(entries: [entry("A", place: spot(51.5, -0.1))], schema: SchemaDraft(placesEnabled: false))

        XCTAssertEqual(map.pins, [])
    }

    func testWithNoPinsThereIsNothingToFrame() {
        XCTAssertNil(EntryMap(entries: [entry("A")], schema: places).framingRegion)
    }

    func testASinglePinIsFramedAtStreetLevel() throws {
        let region = try XCTUnwrap(EntryMap(entries: [entry("A", place: spot(51.5054, -0.0907))], schema: places).framingRegion)

        XCTAssertEqual(region.center.latitude, 51.5054, accuracy: 0.000_001)
        XCTAssertEqual(region.center.longitude, -0.0907, accuracy: 0.000_001)
        // About 800 m tall: street level.
        XCTAssertEqual(region.span.latitudeDelta * 111_000, EntryMap.streetLevelMeters, accuracy: 20)
    }

    func testManyPinsAreAllInsideTheFramedRegion() throws {
        let points = [spot(51.5054, -0.0907), spot(51.5203, -0.1096), spot(51.4613, -0.1156), spot(51.5246, -0.0786)]
        let map = EntryMap(entries: points.enumerated().map { entry("\($0.offset)", place: $0.element) }, schema: places)

        let region = try XCTUnwrap(map.framingRegion)

        for point in points {
            XCTAssertLessThan(abs(point.latitude - region.center.latitude), region.span.latitudeDelta / 2)
            XCTAssertLessThan(abs(point.longitude - region.center.longitude), region.span.longitudeDelta / 2)
        }
        // Framed around the pins, not the whole world.
        XCTAssertLessThan(region.span.latitudeDelta, 0.2)
    }

    func testManyPinsOnTheSameSpotAreFramedAtStreetLevelToo() throws {
        let map = EntryMap(entries: [entry("A", place: spot(51.5, -0.1)), entry("B", place: spot(51.5, -0.1))], schema: places)

        let region = try XCTUnwrap(map.framingRegion)

        XCTAssertEqual(region.span.latitudeDelta * 111_000, EntryMap.streetLevelMeters, accuracy: 20)
    }

    func testFocusingOnOneEntryCentresItsPlaceAtStreetLevel() throws {
        let padella = entry("Padella", place: spot(51.5054, -0.0907))

        let focus = try XCTUnwrap(EntryMap.Focus(entry: padella, schema: places))

        XCTAssertEqual(focus.entryID, padella.id)
        XCTAssertEqual(focus.region.center.latitude, 51.5054, accuracy: 0.000_001)
        XCTAssertEqual(focus.region.center.longitude, -0.0907, accuracy: 0.000_001)
        XCTAssertEqual(focus.region.span.latitudeDelta * 111_000, EntryMap.streetLevelMeters, accuracy: 20)
    }

    func testAnEntryWithoutAPlaceTheListShowsHasNothingToFocusOn() {
        XCTAssertNil(EntryMap.Focus(entry: entry("No Place"), schema: places))
        XCTAssertNil(EntryMap.Focus(entry: entry("A", place: spot(51.5, -0.1)), schema: SchemaDraft(placesEnabled: false)))
    }

    func testPinsShowNamesUntilTheMapIsCrowded() {
        XCTAssertTrue(EntryMap.showsLabels(visiblePinCount: 1))
        XCTAssertTrue(EntryMap.showsLabels(visiblePinCount: EntryMap.crowdedPinCount))
        XCTAssertFalse(EntryMap.showsLabels(visiblePinCount: EntryMap.crowdedPinCount + 1))
    }

    func testWithFavoritesOnlyTheMapPinsJustTheFavorites() {
        let padella = entry("Padella", place: spot(51.5054, -0.0907), favorite: true)
        let prufrock = entry("Prufrock", place: spot(51.5203, -0.1096))
        let entries = [padella, prufrock, entry("No Place", favorite: true)]

        let shown = EntryQuery(filters: [.favoritesOnly]).apply(to: entries, schema: places)
        let map = EntryMap(entries: shown, schema: places)

        XCTAssertEqual(map.pins.map(\.entry), [padella])
        XCTAssertTrue(map.pins.allSatisfy(\.entry.isFavorite))
        XCTAssertEqual(map.unplacedCount, 1)
    }

    private func spot(_ latitude: Double, _ longitude: Double) -> Place {
        Place(latitude: latitude, longitude: longitude, name: nil, address: nil)
    }

    private func entry(_ name: String, place: Place? = nil, favorite: Bool = false) -> Entry {
        Entry(id: EntryID(), name: name, rating: nil, place: place, isFavorite: favorite, fieldValues: [:])
    }
}
