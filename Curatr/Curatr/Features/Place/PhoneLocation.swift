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
///
/// The delegate callbacks hop onto the main actor with `assumeIsolated`, which holds because
/// CLLocationManager calls back on the thread that created it — the main thread, this class being
/// `@MainActor`. Creating the manager anywhere else would break that.
@MainActor
@Observable
final class PhoneLocation: NSObject {
    private(set) var access: LocationAccess
    private(set) var coordinate: CLLocationCoordinate2D?
    /// How many readings have arrived — what a view keys work on, since a coordinate isn't Equatable.
    private(set) var fixCount = 0
    /// Access was allowed but no reading could be taken (indoors, airplane mode). The picker then
    /// carries on without "near you" rather than waiting.
    private(set) var didFail = false

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var hasStarted = false

    override init() {
        access = LocationAccess(manager.authorizationStatus)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    /// Asks for access if it hasn't been decided yet, otherwise takes a reading if allowed. Only the
    /// first call does anything, so coming back to the picker from the pin screen takes no second
    /// reading; iOS itself shows its prompt at most once.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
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
            fixCount += 1
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            if coordinate == nil {
                didFail = true
            }
        }
    }
}
