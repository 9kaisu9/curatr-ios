import CoreLocation
import Observation

/// Whether Curatr may see where the phone is, as the Place picker needs to know it: not asked yet,
/// allowed while the app is in use, or refused (by the user, or by a restriction such as Screen
/// Time). Curatr only ever asks for "While Using the App".
enum LocationAccess: Equatable, Sendable {
    case undecided
    case allowed
    case refused

    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .undecided
        case .authorizedWhenInUse, .authorizedAlways: self = .allowed
        case .denied, .restricted: self = .refused
        @unknown default: self = .refused
        }
    }
}

/// Where the phone is, for the Place picker (#135): asks for While-Using access the first time it's
/// wanted — never at launch — and then takes one reading. No tracking: one fix per picker, and none
/// at all without access.
@MainActor
@Observable
final class PhoneLocation: NSObject {
    private(set) var access: LocationAccess
    private(set) var coordinate: CLLocationCoordinate2D?

    @ObservationIgnored private let manager = CLLocationManager()

    override init() {
        access = LocationAccess(manager.authorizationStatus)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    /// Asks for access if it hasn't been decided yet, otherwise takes a reading if allowed. Safe to
    /// call every time the picker opens: iOS shows its prompt at most once.
    func start() {
        switch access {
        case .undecided: manager.requestWhenInUseAuthorization()
        case .allowed: manager.requestLocation()
        case .refused: break
        }
    }
}

extension PhoneLocation: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            let wasAllowed = access == .allowed
            access = LocationAccess(status)
            if access == .allowed, !wasAllowed {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last?.coordinate else { return }
        MainActor.assumeIsolated {
            coordinate = latest
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // No reading this time: the picker carries on without "near you", as if access were off.
    }
}
