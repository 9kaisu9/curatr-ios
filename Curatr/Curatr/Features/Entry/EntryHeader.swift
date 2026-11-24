import SwiftUI

/// The top of an Entry's screen while viewing: its Main Photo, run edge to edge and up under the
/// status bar (`HeroPhoto`), then its Name large beneath it, and its Rating and Place. With no Main
/// Photo there's nothing above the Name, which leads, just below the nav bar — as a List with no
/// icon does (`ListHeader`).
///
/// The nav bar's buttons float over it (`isFloating`). Once the Name has gone up under the bar,
/// `isNameUnderBar` turns true, and the bar takes its title, ground and line back.
///
/// The status bar's clock and battery take whichever of black or white reads best over the
/// photo's top strip; the screen's ground's (`CuratrPage`) once the bar's ground is back, or with no
/// photo.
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

    @State private var overPhoto: StatusBarColor?
    @Environment(\.curatrPage) private var page

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let mainPhoto = entry.mainPhoto {
                HeroPhoto(
                    photoID: mainPhoto,
                    barBottom: barBottom,
                    statusBarHeight: statusBarHeight,
                    accessibilityLabel: "Open Main Photo",
                    overPhoto: $overPhoto
                ) { onOpenPhoto(mainPhoto) }
            }
            titleBlock
        }
        .curatrStatusBar(isNameUnderBar || entry.mainPhoto == nil ? page.statusBar : overPhoto ?? page.statusBar)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text(entry.name)
                .curatrText(.heroTitle)
                .multilineTextAlignment(.leading)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < barBottom } action: { isNameUnderBar = $0 }
            let place = entry.place(in: schema)
            if schema.ratingEnabled || place != nil {
                HStack(spacing: CuratrSpacing.small) {
                    if schema.ratingEnabled {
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
        .padding(.top, entry.mainPhoto == nil ? barBottom + CuratrSpacing.small : CuratrSpacing.large)
    }
}
