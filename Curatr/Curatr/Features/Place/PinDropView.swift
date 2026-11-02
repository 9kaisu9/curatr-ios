import MapKit
import SwiftUI

/// Picking a Place that Apple's places don't have — a viewpoint, a bench, a pop-up — by moving the
/// map under a fixed pin. The user may name it; Curatr looks up an address for it where it can. A
/// spot with neither is still kept, shown as "Dropped spot" (CONTEXT.md, Place).
///
/// A search across the top only moves the map — to a park, a street, a town — so the pin can be
/// set from there; it never picks the result itself, which is what the search before this screen
/// is for.
///
/// Its controls over the map are Curatr circles (#170): My location, and a compass shown only while
/// the map is turned.
struct PinDropView: View {
    /// Where the map opens: the Place being changed, if there is one.
    let startingAt: Place?
    let onPick: (Place) -> Void

    @State private var position: MapCameraPosition
    @State private var center: CLLocationCoordinate2D?
    @State private var name = ""
    @State private var isSaving = false
    @State private var search = PlaceSearch()
    @State private var isMovingToResult = false
    /// Where the map is pointing, for the compass: how far it's turned, and turning it back.
    @State private var camera: MapCamera?
    /// Used only by the My location circle, which asks for access the first time it's tapped.
    @State private var phone = PhoneLocation()
    /// My location was tapped before access was decided: centre on the phone once it's given.
    @State private var isWaitingToCentre = false
    @FocusState private var isSearchFocused: Bool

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
                // You, as the blue dot, for something to set the pin against — shown only with
                // location access.
                Map(position: $position) {
                    UserAnnotation()
                }
                .mapControls {}
                .onMapCameraChange(frequency: .continuous) { context in
                    center = context.region.center
                    camera = context.camera
                }
                // Search favours wherever the map is now, so "High St" means the one in view.
                .onMapCameraChange(frequency: .onEnd) { context in
                    // Continuous updates can miss MapKit snapping a slight turn back to north.
                    camera = context.camera
                    search.favour(context.region.center)
                }
                Image(systemName: "mappin")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(CuratrColor.error)
                    // The pin's point, not its middle, marks the spot.
                    .offset(y: -17)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .top) { searchOverlay }
            // Bottom-right, clear of the search bar.
            .overlay(alignment: .bottomTrailing) { mapControls }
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
        .curatrNavBar("Pick on map")
        .onChange(of: phone.access) {
            // Refused, nothing to wait for: a later grant in Settings mustn't move the map.
            guard isWaitingToCentre, phone.access != .undecided else { return }
            isWaitingToCentre = false
            if phone.access == .allowed { centreOnPhone() }
        }
    }

    /// Curatr circles over the map, never MapKit's glass ones (ADR-0012): one centres on you, and
    /// a compass, only while the map is turned, turns it back to north.
    private var mapControls: some View {
        VStack(spacing: CuratrSpacing.small) {
            CuratrIconButton(systemImage: "location", accessibilityLabel: "My location") {
                switch phone.access {
                case .allowed: centreOnPhone()
                case .undecided:
                    isWaitingToCentre = true
                    phone.askForAccess()
                case .refused: break
                }
            }
            if let camera, isRotated {
                // An arrow to north, wherever the map has turned it.
                CuratrIconButton(systemImage: "arrow.up", accessibilityLabel: "Reset to north", iconRotation: .degrees(-camera.heading)) {
                    withAnimation { position = .camera(MapNorth.northUp(camera)) }
                }
                .transition(.opacity)
            }
        }
        .animation(.default, value: isRotated)
        .padding(CuratrSpacing.large)
    }

    private var isRotated: Bool {
        camera.map { MapNorth.isRotated(heading: $0.heading) } ?? false
    }

    private func centreOnPhone() {
        withAnimation { position = .userLocation(fallback: position) }
    }

    private var searchOverlay: some View {
        VStack(spacing: CuratrSpacing.small) {
            HStack(spacing: CuratrSpacing.small) {
                CuratrTextField(placeholder: "Search to move the map", text: $search.query)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                if isMovingToResult {
                    ProgressView()
                }
            }
            if isSearchFocused, !search.suggestions.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(search.suggestions, id: \.self) { suggestion in
                            Button {
                                move(to: suggestion)
                            } label: {
                                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                                    Text(suggestion.title)
                                        .curatrText(.rowTitle)
                                    if !suggestion.subtitle.isEmpty {
                                        Text(suggestion.subtitle)
                                            .curatrText(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, CuratrSpacing.small)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 260)
                .padding(.horizontal, CuratrSpacing.cardPadding)
                .background(CuratrColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(CuratrColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            }
        }
        .padding(.horizontal, CuratrSpacing.large)
        .padding(.top, CuratrSpacing.medium)
    }

    /// Centres the map on a search result, close enough in to set the pin precisely.
    private func move(to suggestion: MKLocalSearchCompletion) {
        isSearchFocused = false
        isMovingToResult = true
        Task {
            defer { isMovingToResult = false }
            guard let place = await search.resolve(suggestion) else { return }
            withAnimation {
                position = .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 400, longitudinalMeters: 400))
            }
            search.query = ""
        }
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
