import SwiftUI

/// The top of a List's screen, shown as a list: its picture, run edge to edge and up under the
/// status bar, then its Name large beneath it, whose it is (a Watched List), its description, and
/// any banner an operator's action has put on it.
///
/// The picture is the List's icon at full width:
/// - **a photo**, 340pt tall. A tap opens it whole.
/// - **a symbol**: a band of the List's card colour, the symbol large in its font colour, centred
///   in what shows below the nav bar.
/// - **no icon**: nothing, and the Name leads, just below the nav bar.
///
/// The nav bar's buttons float over it (`isFloating`). The picture scrolls up at a little over half
/// the page's speed, so it lingers as the Entries come up, and stretches when the page is pulled
/// down. Once the Name has gone up under the bar, `isNameUnderBar` turns true, and the bar takes
/// its title, ground and line back.
///
/// The status bar's clock and battery take whichever of black or white reads best over what's
/// behind them: the photo's top strip, measured once it shows, or the card colour; black once the
/// bar's ground is back, or with no picture. Over a photo a faint fade behind them, towards the
/// other colour, keeps a top that's light in one corner and dark in another readable either way.
struct ListHeader: View {
    let details: ListDetails
    let owner: ProfileSummary?
    let moderationNotice: ModerationNotice?
    /// Where the nav bar's bottom edge is, in global space.
    let barBottom: CGFloat
    /// How tall the status bar is: the strip of the photo measured for its colour.
    let statusBarHeight: CGFloat
    @Binding var isNameUnderBar: Bool
    /// Opens the photo icon whole.
    let onOpenPhoto: (PhotoID) -> Void

    /// What reads best over the photo's top strip, once the photo has shown and been measured.
    @State private var overPhoto: StatusBarColor?
    @State private var shownPhoto: UIImage?
    @State private var photoSize: CGSize = .zero

    static let photoHeight: CGFloat = 340
    /// How much of a symbol's band shows below the nav bar.
    static let bandHeightBelowBar: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch details.icon {
            case let .photo(photoID):
                photo(photoID)
            case .symbol:
                band
            case nil:
                EmptyView()
            }
            titleBlock
        }
        .curatrStatusBar(statusBarColor)
        .onChange(of: statusBarHeight) { measurePhoto() }
    }

    private func photo(_ photoID: PhotoID) -> some View {
        Button { onOpenPhoto(photoID) } label: {
            picture(height: Self.photoHeight) {
                Color.clear
                    .overlay {
                        PhotoImage(photoID: photoID, onShow: { shownPhoto = $0; measurePhoto() }) {
                            Rectangle().fill(CuratrColor.lightGray)
                        }
                    }
                    .clipped()
                    .overlay(alignment: .top) { statusBarFade }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open List photo")
        .onGeometryChange(for: CGSize.self, of: \.size) { photoSize = $0; measurePhoto() }
    }

    private var band: some View {
        picture(height: barBottom + Self.bandHeightBelowBar) {
            Rectangle()
                .fill(details.cardColor.color)
                .overlay {
                    ListIconView(icon: details.icon, cardColor: details.cardColor, fontColor: details.fontColor, symbolSize: 72)
                        .padding(.top, barBottom)
                }
        }
        .accessibilityHidden(true)
    }

    /// Full width, scrolling slower than the page and stretching on pull, with a line beneath.
    private func picture<Fill: View>(height: CGFloat, @ViewBuilder fill: () -> Fill) -> some View {
        fill()
            .frame(height: height)
            .frame(maxWidth: .infinity)
            // Up: a little over half the page's speed, sliding under its own bottom edge.
            .visualEffect { content, proxy in
                content.offset(y: max(0, -proxy.frame(in: .scrollView).minY) * 0.45)
            }
            .clipped()
            // Down, past the top: grown from its foot to fill the gap pulling opens above it.
            // After the clip, which would otherwise cut the grown part off at the old top edge.
            .visualEffect { content, proxy in
                content.scaleEffect((height + max(0, proxy.frame(in: .scrollView).minY)) / height, anchor: .bottom)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(CuratrColor.border).frame(height: 1)
            }
    }

    private var statusBarFade: some View {
        LinearGradient(
            colors: [overPhoto == .white ? CuratrColor.black.opacity(0.35) : CuratrColor.white.opacity(0.5), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: barBottom)
        .allowsHitTesting(false)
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
                    .curatrText(.body, color: CuratrColor.gray)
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

    private var statusBarColor: StatusBarColor {
        if isNameUnderBar { return .black }
        switch details.icon {
        case .photo: return overPhoto ?? .black
        case .symbol: return .over(luminance: details.cardColor.luminance)
        case nil: return .black
        }
    }

    private func measurePhoto() {
        guard let shownPhoto,
              let luminance = StatusBarColor.luminance(ofTop: statusBarHeight, of: shownPhoto, filling: photoSize)
        else { return }
        overPhoto = .over(luminance: luminance)
    }
}
