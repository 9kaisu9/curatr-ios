import MapKit
import XCTest
@testable import Curatr

/// #158: "Search this area" — the area filter's bounds, and which Entries pass it.
final class MapAreaTests: XCTestCase {
    private let places = SchemaDraft(placesEnabled: true)
    /// Central London, roughly Soho to Shoreditch and Borough to King's Cross.
    private let london = MapArea(south: 51.50, north: 51.53, west: -0.14, east: -0.07)

    func testAPointOnTheEdgeIsInside() {
        XCTAssertTrue(london.contains(latitude: 51.50, longitude: -0.14))
        XCTAssertTrue(london.contains(latitude: 51.53, longitude: -0.07))
    }

    func testAPointJustOutsideIsNot() {
        XCTAssertFalse(london.contains(latitude: 51.4999, longitude: -0.10))
        XCTAssertFalse(london.contains(latitude: 51.52, longitude: -0.0699))
    }

    func testAnAreaFromAMapRegionSpansItsVisibleBounds() {
        let area = MapArea(region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 51.515, longitude: -0.105),
            span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.07)
        ))

        XCTAssertEqual(area.south, 51.50, accuracy: 0.000_001)
        XCTAssertEqual(area.north, 51.53, accuracy: 0.000_001)
        XCTAssertEqual(area.west, -0.14, accuracy: 0.000_001)
        XCTAssertEqual(area.east, -0.07, accuracy: 0.000_001)
    }

    func testAnAreaAcrossTheAntimeridianWrapsRoundIt() {
        // Fiji's Taveuni sits on the 180th meridian.
        let area = MapArea(region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -16.8, longitude: 179.5),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 2)
        ))

        XCTAssertEqual(area.west, 178.5, accuracy: 0.000_001)
        XCTAssertEqual(area.east, -179.5, accuracy: 0.000_001)
        XCTAssertTrue(area.contains(latitude: -16.8, longitude: 179.9))
        XCTAssertTrue(area.contains(latitude: -16.8, longitude: -179.9))
        XCTAssertFalse(area.contains(latitude: -16.8, longitude: 0))
        XCTAssertFalse(area.contains(latitude: -16.8, longitude: 178))
    }

    func testAnAreaWiderThanTheWorldTakesInEveryLongitude() {
        let area = MapArea(region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 20),
            span: MKCoordinateSpan(latitudeDelta: 100, longitudeDelta: 400)
        ))

        XCTAssertTrue(area.contains(latitude: 10, longitude: -170))
        XCTAssertTrue(area.contains(latitude: 10, longitude: 170))
    }

    func testAnAreaFramesBackToTheRegionItCameFrom() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -16.8, longitude: 179.5),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 2)
        )

        let framed = MapArea(region: region).region

        XCTAssertEqual(framed.center.latitude, -16.8, accuracy: 0.000_001)
        XCTAssertEqual(framed.center.longitude, 179.5, accuracy: 0.000_001)
        XCTAssertEqual(framed.span.latitudeDelta, 1, accuracy: 0.000_001)
        XCTAssertEqual(framed.span.longitudeDelta, 2, accuracy: 0.000_001)
    }

    func testTheAreaFilterKeepsEntriesWhosePlaceIsInsideAndDropsThoseWithoutOne() {
        let entries = [
            entry("Prufrock", place: spot(51.5203, -0.1096)),
            entry("Brixton", place: spot(51.4613, -0.1156)),
            entry("No Place"),
        ]

        let shown = EntryQuery(filters: [.area(london)]).apply(to: entries, schema: places)

        XCTAssertEqual(shown.map(\.name), ["Prufrock"])
    }

    func testTheAreaFilterHasNoEffectWhileTheListHasPlacesOffButIsKept() {
        let entries = [entry("Brixton", place: spot(51.4613, -0.1156)), entry("No Place")]
        let query = EntryQuery(filters: [.area(london)])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: false))

        XCTAssertEqual(shown.map(\.name), ["Brixton", "No Place"])
        XCTAssertFalse(EntryFilter.area(london).applies(to: SchemaDraft(placesEnabled: false)))
        XCTAssertTrue(EntryFilter.area(london).applies(to: places))
        XCTAssertEqual(query.filters, [.area(london)])
    }

    func testSearchingAnAreaAgainReplacesTheAreaFilterAndKeepsTheOthers() {
        let elsewhere = MapArea(south: 48.8, north: 48.9, west: 2.3, east: 2.4)
        var query = EntryQuery(filters: [.ratingRange(min: 7, max: nil), .area(london)])

        query.filter(to: elsewhere)

        XCTAssertEqual(query.filters, [.ratingRange(min: 7, max: nil), .area(elsewhere)])
    }

    func testTheFirstAreaSearchAddsOneAreaFilter() {
        var query = EntryQuery(filters: [.ratingRange(min: 7, max: nil)])

        query.filter(to: london)

        XCTAssertEqual(query.filters, [.ratingRange(min: 7, max: nil), .area(london)])
        XCTAssertEqual(query.area, london)
    }

    private func spot(_ latitude: Double, _ longitude: Double) -> Place {
        Place(latitude: latitude, longitude: longitude, name: nil, address: nil)
    }

    private func entry(_ name: String, place: Place? = nil) -> Entry {
        Entry(id: EntryID(), name: name, rating: nil, place: place, fieldValues: [:])
    }
}
