import MapKit
import SwiftUI

/// The Curatr compass over a map (#170), in place of MapKit's glass `MapCompass` (ADR-0012): it
/// shows only while the map is turned away from north, and turns it back.
enum MapNorth {
    /// How far off north, either way, still counts as north-up: a two-finger pan can leave a
    /// fraction of a degree of rotation nobody meant.
    static let tolerance: CLLocationDirection = 0.5

    static func isRotated(heading: CLLocationDirection) -> Bool {
        let offNorth = heading.truncatingRemainder(dividingBy: 360)
        return min(abs(offNorth), 360 - abs(offNorth)) > tolerance
    }

    /// The map as it is, turned to face north: the same spot, zoom and tilt.
    static func northUp(_ camera: MapCamera) -> MapCamera {
        MapCamera(centerCoordinate: camera.centerCoordinate, distance: camera.distance, heading: 0, pitch: camera.pitch)
    }
}
