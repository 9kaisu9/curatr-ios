import SwiftUI

/// The top of a List's screen, shown as a list: its picture, run edge to edge and up under the
/// status bar, then its Name large beneath it, whose it is (a Watched List), its description, and
/// any banner an operator's action has put on it.
///
/// The picture is the List's icon at full width:
/// - **a photo** (`HeroPhoto`), 340pt tall. A tap opens it whole.
/// - **a symbol**: a band of the List's card colour dotted in its font colour, the symbol large in
///   its font colour on top, centred in what shows below the nav bar. The dots set the band off the
///   page, which is the card colour too (#275).
/// - **no icon**: nothing, and the Name leads, just below the nav bar.
///
/// The nav bar's buttons float over it (`isFloating`). The picture scrolls up at a little over half
/// the page's speed, so it lingers as the Entries come up, and stretches when the page is pulled
/// down. Once the Name has gone up under the bar, `isNameUnderBar` turns true, and the bar takes
/// its title, ground and line back.
///
/// The status bar's clock and battery take whichever of black or white reads best over what's
/// behind them: the photo's top strip, measured once it shows; otherwise the screen's ground, which
/// is the List's card colour (`CuratrPage`), as a symbol's band is.
struct ListHeader: View {
    let details: ListDetails
    let owner: ProfileSummary?
    let moderationNotice: ModerationNotice?
    /// Where the nav bar's bottom edge is, in global space.
    let barBottom: CGFloat
    /// How tall the status bar is: the strip of the photo measured for its colour.
    let statusBarHeight: CGFloat
    /// How far a running refresh holds the page down (`heroPicture`).
    let refreshHold: RefreshHold
    @Binding var isNameUnderBar: Bool
    /// Opens the photo icon whole.
    let onOpenPhoto: (PhotoID) -> Void

    /// What reads best over the photo's top strip, once the photo has shown and been measured.
    @State private var overPhoto: StatusBarColor?
    @Environment(\.curatrPage) private var page

    /// How much of a symbol's band shows below the nav bar.
    static let bandHeightBelowBar: CGFloat = 160

    /// How large the symbol stands on its band.
    static let bandSymbolSize: CGFloat = 72

    /// The dots on a symbol's band: about 3.5pt across, on a 10pt square (#275).
    static let bandDots = DotGrid(diameter: 3.5, spacing: 10)

    /// How strongly the band's dots show the font colour.
    static let bandDotOpacity: Double = 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch details.icon {
            case let .photo(photoID):
                photo(photoID)
            case let .symbol(symbol):
                band(symbol)
            case nil:
                EmptyView()
            }
            titleBlock
        }
        .curatrStatusBar(statusBarColor)
    }

    private func photo(_ photoID: PhotoID) -> some View {
        HeroPhoto(
            photoID: photoID,
            barBottom: barBottom,
            statusBarHeight: statusBarHeight,
            refreshInset: refreshHold.inset,
            accessibilityLabel: "Open List photo",
            overPhoto: $overPhoto
        ) { onOpenPhoto(photoID) }
    }

    /// The card colour, dotted in the font colour (`DotGrid`) so the band reads as a picture against
    /// the page below, which is the card colour too; the symbol on top, outlined as the text is.
    private func band(_ symbol: String) -> some View {
        Rectangle()
            .fill(details.colorPair.drawnCard)
            .overlay {
                Self.bandDots.fill(details.colorPair.drawnFont.opacity(Self.bandDotOpacity))
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: Self.bandSymbolSize))
                    .foregroundStyle(details.colorPair.drawnFont)
                    .curatrTextOutline(isOn: page.outlinesText)
                    .padding(.top, barBottom)
            }
            .heroPicture(height: barBottom + Self.bandHeightBelowBar, refreshInset: refreshHold.inset)
            .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(details.name)
                .curatrText(.heroTitle)
                .multilineTextAlignment(.leading)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < barBottom } action: { isNameUnderBar = $0 }
            // A Watched List is someone else's: whose it is leads to their Profile.
            if let owner {
                NavigationLink(value: ProfileRoute(handle: owner.handle)) {
                    OwnerLinkLabel(owner: owner)
                }
                .buttonStyle(.curatr)
            }
            if !details.description.isEmpty {
                Text(details.description)
                    .curatrText(.body, color: page.secondaryText)
                    .multilineTextAlignment(.leading)
            }
            if let moderationNotice {
                ModerationBanner(notice: moderationNotice)
                    .padding(.top, CuratrSpacing.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, details.icon == nil ? barBottom + CuratrSpacing.small : CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.large)
    }

    /// Over the band, the List's ground (`CuratrPage`) is the card colour too, so both read alike.
    private var statusBarColor: StatusBarColor {
        if isNameUnderBar { return page.statusBar }
        switch details.icon {
        case .photo: return overPhoto ?? page.statusBar
        case .symbol, nil: return page.statusBar
        }
    }
}
