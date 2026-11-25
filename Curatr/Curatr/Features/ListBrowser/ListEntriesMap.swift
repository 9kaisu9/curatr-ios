import MapKit
import SwiftUI

/// A List's Entries as pins on a map (#157), the Map half of the List view's List / Map toggle: every
/// Entry the List's search and filters let through, at its Place. A pin shows the Entry's Rating —
/// never its Name, which the card has — collapsing to a dot once too many are in view; tapping one
/// brings up the Entry's card (`EntryMapCard`), which opens it, and tapping the map around the pins
/// puts the card away.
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
///
/// Asked to focus on one Entry — "This List's Map" on its screen — it centres on that Entry's Place at
/// street level with its card open. One the query hides has no pin, so no card: just its spot.
struct ListEntriesMap: View {
    let map: EntryMap
    let showsRating: Bool
    /// Whether whoever's looking can set the Favorite mark from an Entry's card.
    let canEdit: Bool
    let onOpen: (Entry) -> Void
    let onSetFavorite: (Bool, EntryID) -> Void
    let onShowList: () -> Void
    let onSearchArea: (MapArea) -> Void
    /// The Entry to centre on, cleared once it has been.
    @Binding var focus: EntryMap.Focus?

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
        focus: Binding<EntryMap.Focus?> = .constant(nil),
        showsRating: Bool,
        canEdit: Bool = false,
        onOpen: @escaping (Entry) -> Void,
        onSetFavorite: @escaping (Bool, EntryID) -> Void = { _, _ in },
        onShowList: @escaping () -> Void,
        onSearchArea: @escaping (MapArea) -> Void
    ) {
        self.map = map
        self.showsRating = showsRating
        self.canEdit = canEdit
        self.onOpen = onOpen
        self.onSetFavorite = onSetFavorite
        self.onShowList = onShowList
        self.onSearchArea = onSearchArea
        _focus = focus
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

    /// Whether pins show their labels: until too many are in view at once.
    private var showsLabels: Bool {
        guard let visibleRegion else { return EntryMap.showsLabels(visiblePinCount: map.pins.count) }
        let inView = MapArea(region: visibleRegion)
        return EntryMap.showsLabels(visiblePinCount: map.pins.count { inView.contains($0.place) })
    }

    var body: some View {
        Map(position: $position) {
            if showsPhone {
                UserAnnotation()
            }
            ForEach(map.pins) { pin in
                let rating = showsRating ? pin.entry.rating : nil
                let showsLabel = showsLabels || pin.id == selectedID
                // A pill's nose points at the Place; a crowded map's dot sits centred on it.
                Annotation(
                    pin.entry.name,
                    coordinate: pin.place.coordinate,
                    anchor: showsLabel ? .bottom : .center
                ) {
                    EntryPin(
                        name: pin.entry.name,
                        rating: rating,
                        isFavorite: pin.entry.isFavorite,
                        showsLabel: showsLabel,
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
        // A pin is a button, so this is only ever a tap beside every pin.
        .onTapGesture {
            if selectedID != nil {
                withAnimation(.snappy) { selectedID = nil }
            }
        }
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
        // Initial too: coming from the list, this map is new by the time it's asked.
        .onChange(of: focus, initial: true) { applyFocus() }
        // The map is its own ground, not the List's colours: a coloured List's outlined text
        // (`CuratrPage.outlinesText`) would smear the pins' and notice's small labels.
        .curatrPage(.standard)
    }

    /// Centred on the Place the Entry's screen had, so an edit there that this map's pins haven't
    /// reloaded yet still lands in the right spot.
    private func applyFocus() {
        guard let focus else { return }
        position = .region(focus.region)
        selectedID = focus.entryID
        canSearchArea = false
        self.focus = nil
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
                        .background(CuratrColor.atRest)
                        .curatrPillShape()
                }
                .buttonStyle(.curatr)
                .accessibilityHint("Shows the List")
            }
            if let selectedPin {
                EntryMapCard(
                    entry: selectedPin.entry,
                    address: selectedPin.place.address,
                    showsRating: showsRating,
                    canEdit: canEdit,
                    onOpen: { onOpen(selectedPin.entry) },
                    onSetFavorite: { onSetFavorite($0, selectedPin.id) },
                    onClose: { withAnimation(.snappy) { selectedID = nil } }
                )
            }
        }
        .padding(.horizontal, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.large)
    }
}

/// One Entry's pin. Its label is the Entry's Rating, never its Name: the card a tap brings up
/// already has that, and a map of Names was clutter.
///
/// Every pin is the same orange pill, with a nose underneath, like a map pin's, whose tip is on
/// the Place, so the map reads as one style:
/// - Rated: the number, with a black heart before it on a Favorite.
/// - Unrated, or in a List without Ratings: "–", or just the heart on a Favorite.
/// - Crowded (`showsLabel` false): an orange dot, or an orange circle with the heart on a Favorite.
///
/// The selected pin grows a little and takes a heavier border.
private struct EntryPin: View {
    let name: String
    /// nil when the Entry has none, or the List doesn't use Ratings.
    let rating: Double?
    let isFavorite: Bool
    let showsLabel: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            pin
                // A button, so it casts the pressable shadow, in the pin's own outline.
                .curatrElevation(.pressable)
                // Grown from the nose's tip, so a selected pill still points at its Place.
                .scaleEffect(isSelected ? 1.15 : 1, anchor: showsLabel ? .bottom : .center)
                // A bigger target than a dot itself.
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(isFavorite ? "\(name), Favorite" : name)
        .accessibilityValue(rating.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var borderWeight: CuratrBorderWeight { isSelected ? .selected : .regular }

    /// A pin's shapes stay the same whatever the look: they're map markers, which read as pins only
    /// in a pin's shape. Their border is the theme's.
    @ViewBuilder
    private var pin: some View {
        if showsLabel {
            HStack(spacing: CuratrSpacing.xs) {
                if isFavorite {
                    FavoriteBadge(size: 11, color: CuratrColor.onRating)
                        .accessibilityHidden(true)
                }
                if let rating {
                    Text(rating.formatted(.number.precision(.fractionLength(1))))
                        .curatrText(.control, color: CuratrColor.onRating)
                } else if !isFavorite {
                    Text("–")
                        .curatrText(.control, color: CuratrColor.onRating)
                        .accessibilityHidden(true)
                }
            }
            // A heart alone is shorter than a number; every pill stays one height.
            .frame(minHeight: 20)
            .padding(.horizontal, CuratrSpacing.small + 2)
            .padding(.vertical, CuratrSpacing.xs)
            .padding(.bottom, RatingPinShape.noseHeight)
            .background(RatingPinShape().fill(CuratrColor.rating))
            .curatrBorder(literal: RatingPinShape(), weight: borderWeight)
        } else if isFavorite {
            FavoriteBadge(size: 10, color: CuratrColor.onRating)
                .accessibilityHidden(true)
                .frame(width: 20, height: 20)
                .background(CuratrColor.rating)
                .clipShape(Circle())
                .curatrBorder(literal: Circle(), weight: borderWeight)
        } else {
            Circle()
                .fill(CuratrColor.rating)
                .frame(width: 14, height: 14)
                .curatrBorder(literal: Circle(), weight: borderWeight)
        }
    }
}

/// A pin's outline: a capsule with a small nose centred below it, as one shape so the
/// border runs round both without a seam.
private struct RatingPinShape: InsettableShape {
    static let noseHeight: CGFloat = 6
    static let noseWidth: CGFloat = 10

    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> RatingPinShape {
        RatingPinShape(inset: inset + amount)
    }

    func path(in fullRect: CGRect) -> Path {
        let rect = fullRect.insetBy(dx: inset, dy: inset)
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - Self.noseHeight)
        let capsule = Path(roundedRect: body, cornerRadius: body.height / 2)
        var nose = Path()
        // Starts inside the capsule, so the union leaves no line across the nose's base.
        nose.move(to: CGPoint(x: rect.midX - Self.noseWidth / 2, y: body.maxY - 2))
        nose.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        nose.addLine(to: CGPoint(x: rect.midX + Self.noseWidth / 2, y: body.maxY - 2))
        nose.closeSubpath()
        return capsule.union(nose)
    }
}

/// The card a tapped pin brings up (#265). An Entry with a Main Photo gets it across the top, full
/// width and full bytes, with nothing laid over it; one without has just the text, as a small card.
/// Under the photo: the Name and the Place's address on the left, and on the right the Rating, when
/// the List uses Ratings, beside the Favorite mark — a toggle for someone who can edit, otherwise
/// shown only on a Favorite. Tapping anywhere else on the card opens the Entry.
private struct EntryMapCard: View {
    let entry: Entry
    /// The Place's address; nil for a spot it couldn't be looked up for.
    let address: String?
    let showsRating: Bool
    let canEdit: Bool
    let onOpen: () -> Void
    let onSetFavorite: (Bool) -> Void
    let onClose: () -> Void

    static let photoHeight: CGFloat = 170

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photoID = entry.mainPhoto {
                Button(action: onOpen) {
                    Color.clear
                        .frame(height: Self.photoHeight)
                        .overlay {
                            PhotoImage(photoID: photoID, showsFullBytes: true) {
                                Rectangle().fill(CuratrColor.faint)
                            }
                        }
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(CuratrColor.border).frame(height: 1)
                }
            }
            HStack(alignment: .top, spacing: CuratrSpacing.medium) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                        Text(entry.name)
                            .curatrText(.sectionTitle)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let address {
                            Text(address)
                                .curatrText(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.curatr)
                .accessibilityHint("Opens the Entry")
                .accessibilityIdentifier("EntryMapCard")
                // On the card's one focusable stop, since the container itself never takes focus.
                .accessibilityAction(named: "Close", onClose)
                HStack(spacing: CuratrSpacing.small) {
                    if showsRating {
                        RatingBadge(rating: entry.rating)
                    }
                    favoriteMark
                }
                .fixedSize()
            }
            .padding(CuratrSpacing.cardPadding)
        }
        .curatrShape(.card, fill: CuratrColor.surface, elevation: .floating)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("EntryMapCardContainer")
    }

    @ViewBuilder
    private var favoriteMark: some View {
        if canEdit {
            FavoriteToggle(isFavorite: Binding(get: { entry.isFavorite }, set: onSetFavorite))
        } else if entry.isFavorite {
            FavoriteBadge(size: 18)
                .frame(width: CuratrIconFace.size, height: CuratrIconFace.size)
        }
    }
}
