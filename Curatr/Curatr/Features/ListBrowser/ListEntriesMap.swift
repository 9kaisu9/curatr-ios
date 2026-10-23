import MapKit
import SwiftUI

/// A List's Entries as pins on a map (#157), the Map half of the List view's List / Map toggle: every
/// Entry the List's search and filters let through, at its Place. A pin is a Curatr capsule with the
/// Entry's Name, collapsing to a dot once too many are in view; tapping one brings up a small card
/// of the Entry, which opens it.
///
/// It opens framing every pin — a lone one at street level. With none, it centres on the phone only
/// if location access was already given, and otherwise leaves MapKit's default region: opening the
/// map never asks for access. Entries without a Place are counted under the map, and the count goes
/// back to the list, where they are.
///
/// The map's own controls are Curatr circles over it (ADR-0012): one reframes every pin, and, with
/// access already given, one centres on the phone.
///
/// Once it's been panned or zoomed, a "Search this area" pill narrows the List to what's in view
/// (#158), and a List narrowed that way reopens framing the area it was narrowed to.
struct ListEntriesMap: View {
    let map: EntryMap
    let showsRating: Bool
    let onOpen: (Entry) -> Void
    let onShowList: () -> Void
    let onSearchArea: (MapArea) -> Void

    @State private var position: MapCameraPosition
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var selectedID: EntryID?
    /// Whether the map has been moved by hand since it was framed or last searched.
    @State private var canSearchArea = false
    /// Read once, as the map opens, so showing the phone never prompts for access.
    private let showsPhone: Bool

    /// `area` is what the List is narrowed to, if anything: the map opens framing it.
    init(
        map: EntryMap,
        area: MapArea?,
        showsRating: Bool,
        onOpen: @escaping (Entry) -> Void,
        onShowList: @escaping () -> Void,
        onSearchArea: @escaping (MapArea) -> Void
    ) {
        self.map = map
        self.showsRating = showsRating
        self.onOpen = onOpen
        self.onShowList = onShowList
        self.onSearchArea = onSearchArea
        let showsPhone = LocationAccess(CLLocationManager().authorizationStatus) == .allowed
        self.showsPhone = showsPhone
        _position = State(initialValue: area.map { .region($0.region) } ?? Self.framing(map, showsPhone: showsPhone))
    }

    /// Every pin in view, or else the phone when access was already given, or else MapKit's default.
    private static func framing(_ map: EntryMap, showsPhone: Bool) -> MapCameraPosition {
        if let region = map.framingRegion {
            .region(region)
        } else if showsPhone {
            .userLocation(fallback: .automatic)
        } else {
            .automatic
        }
    }

    private var selectedPin: EntryMap.Pin? {
        map.pins.first { $0.id == selectedID }
    }

    /// Whether pins show Names: until too many are in view at once.
    private var showsNames: Bool {
        guard let visibleRegion else { return EntryMap.showsNames(visiblePinCount: map.pins.count) }
        let inView = MapArea(region: visibleRegion)
        return EntryMap.showsNames(visiblePinCount: map.pins.count { inView.contains($0.place) })
    }

    var body: some View {
        Map(position: $position) {
            if showsPhone {
                UserAnnotation()
            }
            ForEach(map.pins) { pin in
                Annotation(pin.entry.name, coordinate: pin.place.coordinate, anchor: .center) {
                    EntryPin(
                        name: pin.entry.name,
                        isFavorite: pin.entry.isFavorite,
                        showsName: showsNames || pin.id == selectedID,
                        isSelected: pin.id == selectedID
                    ) {
                        withAnimation(.snappy) { selectedID = pin.id }
                    }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {}
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
            // Only a move by hand offers a search: never the map framing itself.
            if position.positionedByUser {
                canSearchArea = true
            }
        }
        .overlay(alignment: .top) { searchAreaButton }
        .overlay(alignment: .topTrailing) { controls }
        .overlay(alignment: .bottom) { bottomCard }
        // A pin filtered away by a new search takes its card with it.
        .onChange(of: map.pins.map(\.id)) {
            if selectedPin == nil { selectedID = nil }
        }
    }

    @ViewBuilder
    private var searchAreaButton: some View {
        if canSearchArea, let visibleRegion {
            CuratrPillButton(title: "Search this area", compact: true) {
                canSearchArea = false
                onSearchArea(MapArea(region: visibleRegion))
            }
            .padding(.top, CuratrSpacing.large)
            .transition(.opacity)
        }
    }

    private var controls: some View {
        VStack(spacing: CuratrSpacing.small) {
            if map.framingRegion != nil {
                CuratrIconButton(systemImage: "arrow.up.left.and.arrow.down.right", accessibilityLabel: "Show every Entry") {
                    withAnimation { position = Self.framing(map, showsPhone: showsPhone) }
                    canSearchArea = false
                }
            }
            if showsPhone {
                CuratrIconButton(systemImage: "location", accessibilityLabel: "My location") {
                    withAnimation { position = .userLocation(fallback: position) }
                }
            }
        }
        .padding(CuratrSpacing.large)
    }

    /// The count of Entries without a Place, kept in view even while a pin's card is open, above it.
    private var bottomCard: some View {
        VStack(spacing: CuratrSpacing.small) {
            if let notice = map.unplacedNotice {
                Button(action: onShowList) {
                    Label(notice, systemImage: "list.bullet")
                        .curatrText(.control)
                        .padding(.horizontal, CuratrSpacing.medium)
                        .frame(minHeight: 36)
                        .background(CuratrColor.white)
                        .curatrPillShape()
                }
                .buttonStyle(.curatr)
                .accessibilityHint("Shows the List")
            }
            if let selectedPin {
                EntryMapCard(entry: selectedPin.entry, showsRating: showsRating) {
                    onOpen(selectedPin.entry)
                } onClose: {
                    withAnimation(.snappy) { selectedID = nil }
                }
            }
        }
        .padding(.horizontal, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.large)
    }
}

/// One Entry's pin: a bordered capsule with its Name, or a bordered dot while the map is crowded.
/// A Favorite's pin carries the Favorite mark, beside its Name or in place of the dot's fill.
private struct EntryPin: View {
    let name: String
    let isFavorite: Bool
    let showsName: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if showsName {
                    HStack(spacing: CuratrSpacing.xs) {
                        if isFavorite {
                            FavoriteBadge(size: 12)
                                .accessibilityHidden(true)
                        }
                        Text(name)
                            .curatrText(.control)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: 160)
                    .padding(.horizontal, CuratrSpacing.medium)
                    .padding(.vertical, CuratrSpacing.xs + 2)
                    .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
                    .curatrPillShape()
                } else if isFavorite {
                    FavoriteBadge(size: 10)
                        .accessibilityHidden(true)
                        .frame(width: 20, height: 20)
                        .background(CuratrColor.white)
                        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                        .clipShape(Circle())
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                } else {
                    Circle()
                        .fill(CuratrColor.primaryActive)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                        // A bigger target than the dot itself.
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
            }
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(isFavorite ? "\(name), Favorite" : name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The card a tapped pin brings up: the Entry's Main Photo, Name, Favorite mark and Rating, opening
/// the Entry.
private struct EntryMapCard: View {
    let entry: Entry
    let showsRating: Bool
    let onOpen: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            Button(action: onOpen) {
                HStack(spacing: CuratrSpacing.medium) {
                    MainPhotoThumbnail(photoID: entry.mainPhoto)
                    VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                        HStack(spacing: CuratrSpacing.xs) {
                            Text(entry.name)
                                .curatrText(.rowTitle)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if entry.isFavorite {
                                FavoriteBadge()
                            }
                        }
                        if showsRating {
                            RatingBadge(rating: entry.rating)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(CuratrColor.gray)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.curatr)
            .accessibilityHint("Opens the Entry")
            CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close", action: onClose)
        }
        .padding(CuratrSpacing.cardPadding)
        .background(CuratrColor.white)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }
}
