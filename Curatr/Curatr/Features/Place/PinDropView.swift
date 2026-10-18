import MapKit
import SwiftUI

/// Picking a Place that Apple's places don't have — a viewpoint, a bench, a pop-up — by moving the
/// map under a fixed pin. The user may name it; Curatr looks up an address for it where it can. A
/// spot with neither is still kept, shown as "Dropped spot" (CONTEXT.md, Place).
struct PinDropView: View {
    /// Where the map opens: the Place being changed, if there is one.
    let startingAt: Place?
    let onPick: (Place) -> Void

    @State private var position: MapCameraPosition
    @State private var center: CLLocationCoordinate2D?
    @State private var name = ""
    @State private var isSaving = false

    init(startingAt: Place?, onPick: @escaping (Place) -> Void) {
        self.startingAt = startingAt
        self.onPick = onPick
        if let startingAt {
            let coordinate = CLLocationCoordinate2D(latitude: startingAt.latitude, longitude: startingAt.longitude)
            _position = State(initialValue: .region(
                MKCoordinateRegion(center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800)
            ))
            _center = State(initialValue: coordinate)
        } else {
            _position = State(initialValue: .userLocation(fallback: .automatic))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Map(position: $position)
                    .onMapCameraChange(frequency: .continuous) { context in
                        center = context.region.center
                    }
                Image(systemName: "mappin")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(CuratrColor.error)
                    // The pin's point, not its middle, marks the spot.
                    .offset(y: -17)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text("Move the map until the pin marks the spot.")
                    .curatrText(.caption)
                FieldLabel(text: "Name (Optional)")
                CuratrTextField(placeholder: "e.g. Grandma's bench", text: $name)
                CuratrPillButton(title: isSaving ? "Finding the address…" : "Use this spot", fillWidth: true, action: use)
                    .disabled(center == nil || isSaving)
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
            .background(CuratrColor.background)
        }
        .navigationTitle("Pick on map")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func use() {
        guard let center else { return }
        isSaving = true
        Task {
            let address = await Place.address(at: center)
            onPick(Place(pinnedAt: center, name: name, address: address))
        }
    }
}
