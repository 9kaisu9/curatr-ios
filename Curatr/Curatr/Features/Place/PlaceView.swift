import MapKit
import SwiftUI

/// An Entry's Place on the Entry screen comes in two parts, each offering to open the Place in Apple
/// Maps or Google Maps, or — from a List that can show it — on that List's own map (`OpenInMapsChoice`):
/// `PlaceAddressPill`, a one-line pill beside the Rating in the header, and `PlaceMap`, a small map
/// below every Field.

/// The Place in one line — its address, or its name or "Dropped spot" when it has none — as a pill
/// that sits beside the `RatingBadge`.
struct PlaceAddressPill: View {
    let place: Place
    /// Shows the Entry on its List's map, when the screen behind can.
    var showOnListMap: (() -> Void)?

    @State private var isChoosingMaps = false

    var body: some View {
        Button { isChoosingMaps = true } label: {
            Label(place.address ?? place.title, systemImage: "mappin.and.ellipse")
                .curatrText(.control)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, CuratrSpacing.medium)
                .frame(minHeight: 32)
                .background(CuratrColor.atRest)
                // Flat, though it opens Maps: it sits beside the Rating, a label, and a shadow on
                // one of the two looked wrong. Its pin says it goes somewhere. The one exception to
                // `CuratrElevation`'s rule.
                .curatrPillShape(elevation: .flat)
        }
        .buttonStyle(.curatr)
        .accessibilityHint("Opens in Maps")
        .openInMapsChoice(place, showOnListMap: showOnListMap, isPresented: $isChoosingMaps)
    }
}

/// A small map of the Place with its pin. A picture of where, not something to pan — the tap is the
/// way in to Apple Maps.
struct PlaceMap: View {
    let place: Place
    /// Shows the Entry on its List's map, when the screen behind can.
    var showOnListMap: (() -> Void)?

    @State private var isChoosingMaps = false

    var body: some View {
        Button { isChoosingMaps = true } label: {
            Map(initialPosition: .region(region), interactionModes: []) {
                Marker(place.title, coordinate: place.coordinate)
            }
            .frame(height: 180)
            // A card's corners, and raised, since the map is a button into Apple Maps.
            .curatrShape(.card, elevation: .pressable)
            .allowsHitTesting(false)
            .curatrContentShape(.card)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel("Map of \(place.title)")
        .accessibilityHint("Opens in Maps")
        .openInMapsChoice(place, showOnListMap: showOnListMap, isPresented: $isChoosingMaps)
    }

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 600, longitudinalMeters: 600)
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// This Place pinned at its exact point in Google Maps — by point rather than by name, since a
    /// search for the name could land on another branch of the same place. An https link, so it
    /// opens the Google Maps app when it's installed and the website when it isn't.
    var googleMapsURL: URL {
        var components = URLComponents(string: "https://www.google.com/maps/search/")!
        components.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: "\(latitude),\(longitude)"),
        ]
        return components.url!
    }

    /// Opens this Place in Apple Maps, pinned and labelled with its title.
    func openInMaps() {
        let mapItem = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
        mapItem.name = title
        mapItem.openInMaps()
    }
}

/// Asks which map to open the Place in — the List's own, when there is one to go back to, Apple
/// Maps or Google Maps — or to stay put.
private struct OpenInMapsChoice: ViewModifier {
    let place: Place
    let showOnListMap: (() -> Void)?
    @Binding var isPresented: Bool

    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.curatrActionSheet(
            "Open \(place.title) in",
            isPresented: $isPresented,
            actions: actions
        )
    }

    private var actions: [CuratrDialogAction] {
        var actions: [CuratrDialogAction] = []
        if let showOnListMap {
            actions.append(CuratrDialogAction("This List's Map", action: showOnListMap))
        }
        actions.append(CuratrDialogAction("Apple Maps", action: place.openInMaps))
        actions.append(CuratrDialogAction("Google Maps") { openURL(place.googleMapsURL) })
        actions.append(.cancel())
        return actions
    }
}

private extension View {
    func openInMapsChoice(_ place: Place, showOnListMap: (() -> Void)?, isPresented: Binding<Bool>) -> some View {
        modifier(OpenInMapsChoice(place: place, showOnListMap: showOnListMap, isPresented: isPresented))
    }
}
