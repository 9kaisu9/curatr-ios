import MapKit

/// What one List's map shows (#157): a pin for every Entry its query lets through that holds a Place
/// the List shows, and a count of those that don't — so an Entry missing from the map is accounted
/// for rather than hidden silently. Sort doesn't matter here; search and filters do, since the map is
/// handed exactly the Entries the list would show.
struct EntryMap: Equatable {
    struct Pin: Identifiable, Equatable {
        let entry: Entry
        let place: Place

        var id: EntryID { entry.id }
    }

    /// One Entry to centre the map on at street level, as "This List's Map" on its screen asks —
    /// at its Place as that screen has it, which may be newer than this map's own pins.
    struct Focus: Equatable {
        let entryID: EntryID
        let region: MKCoordinateRegion

        /// `nil` when the Entry has no Place `schema` shows.
        init?(entry: Entry, schema: SchemaDraft) {
            guard let place = entry.place(in: schema) else { return nil }
            entryID = entry.id
            region = EntryMap.streetLevel(around: place.coordinate)
        }

        static func == (lhs: Focus, rhs: Focus) -> Bool {
            lhs.entryID == rhs.entryID
                && lhs.region.center.latitude == rhs.region.center.latitude
                && lhs.region.center.longitude == rhs.region.center.longitude
        }
    }

    let pins: [Pin]
    let unplacedCount: Int

    /// How tall a region a lone pin is framed in: street level.
    static let streetLevelMeters: CLLocationDistance = 800
    /// The most pins that can be in view with their Names before they collapse to dots.
    static let crowdedPinCount = 12

    /// `entries` as pins under `schema`: a Place kept from before Places were switched off stays
    /// hidden here too.
    init(entries: [Entry], schema: SchemaDraft) {
        var pins: [Pin] = []
        var unplacedCount = 0
        for entry in entries {
            if let place = entry.place(in: schema) {
                pins.append(Pin(entry: entry, place: place))
            } else {
                unplacedCount += 1
            }
        }
        self.pins = pins
        self.unplacedCount = unplacedCount
    }

    /// What the map says about Entries it can't show, or `nil` when every one has a Place.
    var unplacedNotice: String? {
        switch unplacedCount {
        case 0: nil
        case 1: "1 Entry has no Place"
        default: "\(unplacedCount) Entries have no Place"
        }
    }

    /// A region showing every pin with some room around the edges, or `nil` with none to show.
    /// Pins all on one spot are framed at street level, as a single one is.
    var framingRegion: MKCoordinateRegion? {
        guard let first = pins.first?.place else { return nil }
        var (minLatitude, maxLatitude) = (first.latitude, first.latitude)
        var (minLongitude, maxLongitude) = (first.longitude, first.longitude)
        for place in pins.dropFirst().map(\.place) {
            minLatitude = min(minLatitude, place.latitude)
            maxLatitude = max(maxLatitude, place.latitude)
            minLongitude = min(minLongitude, place.longitude)
            maxLongitude = max(maxLongitude, place.longitude)
        }
        let center = CLLocationCoordinate2D(latitude: (minLatitude + maxLatitude) / 2, longitude: (minLongitude + maxLongitude) / 2)
        let streetLevel = Self.streetLevel(around: center)
        // A quarter again around the pins, so none sits on the edge under a control.
        let latitudeDelta = (maxLatitude - minLatitude) * 1.5
        let longitudeDelta = (maxLongitude - minLongitude) * 1.5
        guard latitudeDelta > streetLevel.span.latitudeDelta || longitudeDelta > streetLevel.span.longitudeDelta else {
            return streetLevel
        }
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(
                latitudeDelta: min(max(latitudeDelta, streetLevel.span.latitudeDelta), 180),
                longitudeDelta: min(max(longitudeDelta, streetLevel.span.longitudeDelta), 360)
            )
        )
    }

    static func streetLevel(around center: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(center: center, latitudinalMeters: streetLevelMeters, longitudinalMeters: streetLevelMeters)
    }

    /// Whether pins show their label — the Entry's Rating — or collapse to dots because too many
    /// are in view.
    static func showsLabels(visiblePinCount: Int) -> Bool {
        visiblePinCount <= crowdedPinCount
    }
}
