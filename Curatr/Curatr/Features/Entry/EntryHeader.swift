import SwiftUI

/// PROTOTYPE: the Entry's header in each of `EntryHeroVariant`'s looks (EntryHeroPrototype.swift).
struct EntryHeader: View {
    let entry: Entry
    let schema: SchemaDraft
    /// Where the nav bar's bottom edge is, in global space.
    let barBottom: CGFloat
    /// How tall the status bar is: the strip of the photo measured for its colour.
    let statusBarHeight: CGFloat
    @Binding var isNameUnderBar: Bool
    /// Shows the Entry on its List's map, when the screen behind can.
    var showOnListMap: (() -> Void)?
    /// Opens the Main Photo whole.
    let onOpenPhoto: (PhotoID) -> Void

    @AppStorage(EntryHeroVariant.storageKey) private var variant: EntryHeroVariant = .framed
    @AppStorage(EntryHeroVariant.imageKey) private var image: EntryHeroImage = .sample
    @State private var overPhoto: StatusBarColor?

    /// Whether there's a photo to show: the Entry's own, or the sample in its place.
    private var hasPhoto: Bool {
        switch image {
        case .own: entry.mainPhoto != nil
        case .sample: true
        case .none: false
        }
    }

    /// The photo to show; nil is the sample.
    private var photoID: PhotoID? {
        image == .own ? entry.mainPhoto : nil
    }

    private var isFramed: Bool { hasPhoto && variant == .framed }
    private var isPoster: Bool { hasPhoto && variant == .poster }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if hasPhoto {
                switch variant {
                case .list:
                    hero(height: 340)
                case .tall:
                    hero(height: UIScreen.main.bounds.width * 5 / 4)
                case .poster:
                    hero(height: 460)
                        .overlay(alignment: .bottomLeading) { posterName }
                case .framed:
                    framed
                }
            }
            titleBlock
        }
        .curatrStatusBar(isNameUnderBar || !hasPhoto || isFramed ? .black : overPhoto ?? .black)
    }

    private func hero(height: CGFloat) -> some View {
        HeroPhoto(
            photoID: photoID,
            barBottom: barBottom,
            statusBarHeight: statusBarHeight,
            accessibilityLabel: "Open Main Photo",
            height: height,
            overPhoto: $overPhoto,
            onOpen: open
        )
    }

    // MARK: 1 Framed

    private var framed: some View {
        Button(action: open) {
            PrototypeEntryPhotoFill(photoID: photoID)
                .aspectRatio(4 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
                .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        }
        .buttonStyle(.curatr)
        .accessibilityLabel("Open Main Photo")
        // The Rating as a sticker, half over the photo's foot.
        .overlay(alignment: .bottomLeading) {
            if schema.ratingEnabled {
                RatingBadge(rating: entry.rating)
                    .offset(y: 16)
                    .padding(.leading, CuratrSpacing.medium)
            }
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, barBottom + CuratrSpacing.small)
    }

    // MARK: 3 Poster

    private var posterName: some View {
        Text(entry.name)
            .curatrText(.heroTitle, color: CuratrColor.white)
            .multilineTextAlignment(.leading)
            .accessibilityAddTraits(.isHeader)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < barBottom } action: { isNameUnderBar = $0 }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.top, 80)
            .padding(.bottom, CuratrSpacing.large)
            .background(
                LinearGradient(colors: [.clear, CuratrColor.black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
            )
            .allowsHitTesting(false)
    }

    // MARK: Beneath

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            if !isPoster {
                Text(entry.name)
                    .curatrText(.heroTitle)
                    .multilineTextAlignment(.leading)
                    .accessibilityAddTraits(.isHeader)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < barBottom } action: { isNameUnderBar = $0 }
            }
            let place = entry.place(in: schema)
            let showsRating = schema.ratingEnabled && !isFramed
            if showsRating || place != nil {
                HStack(spacing: CuratrSpacing.small) {
                    if showsRating {
                        RatingBadge(rating: entry.rating)
                    }
                    if let place {
                        PlaceAddressPill(place: place, showOnListMap: showOnListMap)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, hasPhoto ? (isFramed && schema.ratingEnabled ? CuratrSpacing.large + 16 : CuratrSpacing.large) : barBottom + CuratrSpacing.small)
    }

    private func open() {
        if let photoID { onOpenPhoto(photoID) }
    }
}
