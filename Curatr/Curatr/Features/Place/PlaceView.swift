import MapKit
import SwiftUI

/// An Entry's Place on the Entry screen: its name (or address), a small map, and a tap that opens
/// it in Apple Maps. The map is a picture of where, not something to pan — the tap is the way in.
struct PlaceView: View {
    let place: Place

    var body: some View {
        Button(action: openInMaps) {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Map(initialPosition: .region(region), interactionModes: []) {
                    Marker(place.title, coordinate: coordinate)
                }
                .frame(height: 140)
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(CuratrColor.border, lineWidth: 1)
                )
                .allowsHitTesting(false)
                PlaceTitle(place: place)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityHint("Opens in Maps")
    }

    private var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
    }

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(center: coordinate, latitudinalMeters: 600, longitudinalMeters: 600)
    }

    private func openInMaps() {
        let mapItem = MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
        mapItem.name = place.title
        mapItem.openInMaps()
    }
}
