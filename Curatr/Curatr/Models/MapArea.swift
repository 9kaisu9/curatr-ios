import MapKit

/// The part of the map a List was narrowed to by "Search this area" (#158): the visible region's
/// bounds, as latitudes and longitudes. One that crosses the antimeridian has a `west` greater than
/// its `east`, and takes in the longitudes either side of ±180°.
struct MapArea: Hashable, Codable, Sendable {
    var south: Double
    var north: Double
    var west: Double
    var east: Double

    /// Whether a point is inside, edges included.
    func contains(latitude: Double, longitude: Double) -> Bool {
        guard (south...north).contains(latitude) else { return false }
        return west <= east ? (west...east).contains(longitude) : longitude >= west || longitude <= east
    }

    func contains(_ place: Place) -> Bool {
        contains(latitude: place.latitude, longitude: place.longitude)
    }
}

extension MapArea {
    /// The bounds of a map region, as "Search this area" takes them from what's on screen. A region
    /// wider than the world takes in every longitude.
    init(region: MKCoordinateRegion) {
        let halfLatitude = region.span.latitudeDelta / 2
        south = max(region.center.latitude - halfLatitude, -90)
        north = min(region.center.latitude + halfLatitude, 90)
        if region.span.longitudeDelta >= 360 {
            (west, east) = (-180, 180)
        } else {
            let halfLongitude = region.span.longitudeDelta / 2
            west = Self.wrapped(region.center.longitude - halfLongitude)
            east = Self.wrapped(region.center.longitude + halfLongitude)
        }
    }

    /// The region this area spans, to frame it on the map.
    var region: MKCoordinateRegion {
        let longitudeDelta = west <= east ? east - west : east + 360 - west
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: Self.wrapped(west + longitudeDelta / 2)),
            span: MKCoordinateSpan(latitudeDelta: north - south, longitudeDelta: longitudeDelta)
        )
    }

    /// A longitude brought back into -180°...180°.
    private static func wrapped(_ longitude: Double) -> Double {
        guard !(-180...180).contains(longitude) else { return longitude }
        var shifted = (longitude + 180).truncatingRemainder(dividingBy: 360)
        if shifted < 0 { shifted += 360 }
        return shifted - 180
    }
}
