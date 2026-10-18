import CoreLocation
import MapKit

/// Turns a place as someone said it ("Padella in Borough") into a Place — for Voice Entry, whose
/// extraction hears only words (#139).
protocol PlaceResolver: Sendable {
    /// The best match for `phrase` among Apple's places, as a snapshot; `nil` when there's none, or
    /// the search fails.
    func topMatch(for phrase: String) async -> Place?
}

/// Apple Maps search, as the Place picker's: points of interest and addresses, favouring those
/// near the phone when Curatr may already see where it is. It never asks for location access
/// itself — that's the picker's to ask, the first time it opens — and waits at most a moment for
/// a reading, searching without one rather than holding the Voice Entry up.
struct MapKitPlaceResolver: PlaceResolver {
    func topMatch(for phrase: String) async -> Place? {
        let here = await Self.phoneCoordinate()
        return await Self.search(phrase, near: here)
    }

    @MainActor
    private static func search(_ phrase: String, near coordinate: CLLocationCoordinate2D?) async -> Place? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = phrase
        request.resultTypes = [.pointOfInterest, .address]
        if let coordinate {
            request.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
        }
        guard let mapItem = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        return Place(mapItem: mapItem)
    }

    /// Where the phone is, if access was already allowed and a reading arrives within two seconds.
    private static func phoneCoordinate() async -> CLLocationCoordinate2D? {
        // On the main actor, where Curatr's location managers live (`PhoneLocation`).
        let access = await MainActor.run { LocationAccess(CLLocationManager().authorizationStatus) }
        guard access == .allowed else { return nil }
        return await withTaskGroup(of: CLLocationCoordinate2D?.self) { group in
            group.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location { return location.coordinate }
                    }
                } catch {}
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(2))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
