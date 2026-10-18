import MapKit
import Observation

/// Search-as-you-type over Apple's places for the Place picker: `MKLocalSearchCompleter` suggests
/// as the query changes, and `resolve(_:)` turns the one picked into a `Place` with a real point.
/// It asks for no location access itself: given where the phone is (`PhoneLocation`), it favours
/// results near there and can list what's nearby (#135).
@MainActor
@Observable
final class PlaceSearch: NSObject {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var isFailed = false

    var query = "" {
        didSet {
            isFailed = false
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                completer.cancel()
                suggestions = []
            } else {
                completer.queryFragment = query
            }
        }
    }

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.resultTypes = [.pointOfInterest, .address]
        completer.delegate = self
    }

    /// Favours suggestions near `coordinate` — "Padella" finds the one around the corner first.
    func favour(_ coordinate: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
    }

    /// Apple's places within a short walk of `coordinate`, closest first. Empty when there are none,
    /// or the search fails — the picker just doesn't offer any.
    func nearby(_ coordinate: CLLocationCoordinate2D) async -> [Place] {
        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 300)
        guard let mapItems = try? await MKLocalSearch(request: request).start().mapItems else { return [] }
        return Place.nearby(mapItems.map(Place.init(mapItem:)), to: coordinate, limit: 15)
    }

    /// The Place a suggestion stands for: the first match of a full search for it, as a snapshot.
    /// `nil` when the search finds nothing, or fails.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> Place? {
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: suggestion))
        guard let mapItem = try? await search.start().mapItems.first else { return nil }
        return Place(mapItem: mapItem)
    }
}

extension PlaceSearch: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        MainActor.assumeIsolated {
            suggestions = results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            suggestions = []
            isFailed = true
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

extension Place {
    /// `places` closest to `coordinate` first, at most `limit` of them, each only once.
    static func nearby(_ places: [Place], to coordinate: CLLocationCoordinate2D, limit: Int) -> [Place] {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        var seen = Set<Place>()
        return places
            .filter { seen.insert($0).inserted }
            .sorted {
                here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
                    < here.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
            }
            .prefix(limit)
            .map { $0 }
    }

    /// A spot dropped as a pin: its point, the name the user gave it if any, and whatever address
    /// could be found for it. A blank name is none; one too long for the server is cut to fit.
    init(pinnedAt coordinate: CLLocationCoordinate2D, name: String, address: String?) {
        self.init(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty.map { String($0.prefix(200)) },
            address: address?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty.map { String($0.prefix(500)) }
        )
    }

    /// The one-line address Apple has for a point, or `nil` when it has none or can't be reached —
    /// a pin is kept either way.
    static func address(at coordinate: CLLocationCoordinate2D) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let request = MKReverseGeocodingRequest(location: location),
            let mapItem = try? await request.mapItems.first
        else { return nil }
        return mapItem.address?.shortAddress ?? mapItem.address?.fullAddress
    }
}

extension Place {
    /// A snapshot of one of Apple's places as it is now: its point, its name, and its address on
    /// one line. A name that only repeats the address — what a search for a street address returns —
    /// is left out, so an address reads as an address rather than as a place called one. A blank
    /// name or address is none, never an empty string the server would refuse.
    init(mapItem: MKMapItem) {
        let coordinate = mapItem.location.coordinate
        let address = [mapItem.address?.shortAddress, mapItem.address?.fullAddress]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        let name = mapItem.name?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
            .flatMap { name in address?.hasPrefix(name) == true ? nil : name }
        self.init(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            name: name.map { String($0.prefix(200)) },
            address: address.map { String($0.prefix(500)) }
        )
    }
}
