import MapKit
import SwiftUI

/// An Entry's Place on the Entry screen comes in two parts, each opening the Place in Apple Maps:
/// `PlaceAddressPill`, a one-line pill beside the Rating in the header, and `PlaceMap`, a small map
/// below every Field.

/// The Place in one line — its address, or its name or "Dropped spot" when it has none — as a pill
/// that sits beside the `RatingBadge`.
struct PlaceAddressPill: View {
    let place: Place

    var body: some View {
        Button(action: place.openInMaps) {
            Label(place.address ?? place.title, systemImage: "mappin.and.ellipse")
                .curatrText(.control)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, CuratrSpacing.medium)
                .frame(minHeight: 32)
                .background(CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
        .accessibilityHint("Opens in Maps")
    }
}

/// A small map of the Place with its pin. A picture of where, not something to pan — the tap is the
/// way in to Apple Maps.
struct PlaceMap: View {
    let place: Place

    var body: some View {
        Button(action: place.openInMaps) {
            Map(initialPosition: .region(region), interactionModes: []) {
                Marker(place.title, coordinate: place.coordinate)
            }
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(CuratrColor.border, lineWidth: 1)
            )
            .allowsHitTesting(false)
            .contentShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .accessibilityLabel("Map of \(place.title)")
        .accessibilityHint("Opens in Maps")
    }

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 600, longitudinalMeters: 600)
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Opens this Place in Apple Maps, pinned and labelled with its title.
    func openInMaps() {
        let mapItem = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
        mapItem.name = title
        mapItem.openInMaps()
    }
}
