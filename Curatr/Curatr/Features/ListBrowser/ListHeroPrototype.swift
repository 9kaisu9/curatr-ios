import SwiftUI

// PROTOTYPE — throwaway, lives only on kaisu/prototype-list-hero. Never merge.
//
// Question: how should a List's screen give its main image more weight — where do the List's Name
// and description go, and how does the screen behave as the Entries scroll under the nav bar?
//
// Four headers for `ListEntriesView`, switched from a DEBUG-only bar at the foot of the screen
// (remembered across launches, so a variant survives a relaunch):
//
//   Today       — as shipped: 80pt circle, Name in the nav bar, description centred under it.
//   Full-bleed  — the image runs edge to edge and up under the status bar; the nav bar's buttons
//                 float over it. Name large and left-aligned beneath the image, description under
//                 that. Pulling down stretches the image. Once the Name scrolls under the bar, the
//                 bar takes its ground, title and line back.
//   Poster      — a tall portrait image, Name and owner set in white on a dark fade at its foot,
//                 description below on the ground. The image scrolls slower than the page
//                 (parallax) and stretches on pull. The bar reveals its title the same way.
//   Card        — the nav bar stays as it is, Name and all; the image is a big bordered card in the
//                 page's margins, description left-aligned beneath it. Scrolls like today.

enum ListHeroVariant: String, CaseIterable {
    case today, fullBleed, poster, card

    var label: String {
        switch self {
        case .today: "Today"
        case .fullBleed: "A · Full-bleed"
        case .poster: "B · Poster"
        case .card: "C · Card"
        }
    }

    /// Whether the nav bar floats over the image, its title coming back once the Name scrolls away.
    var floatsBar: Bool { self == .fullBleed || self == .poster }

    static let storageKey = "prototype.listHeroVariant"
    /// The fakes have no photos and few Entries, so the switcher can stand a sample photo in for
    /// every List's icon and pad the list out with filler rows to scroll through.
    static let samplePhotoKey = "prototype.listHeroSamplePhoto"
    static let fillerKey = "prototype.listHeroFiller"
}

/// The sample photo, cropped to fill, standing in for the List's own.
struct ListHeroSamplePhoto: View {
    var body: some View {
        Image("PrototypeListHeroSample")
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Twenty rows shaped like `EntryRow`, for something to scroll.
struct ListHeroFillerRows: View {
    var body: some View {
        ForEach(1...20, id: \.self) { index in
            HStack(spacing: CuratrSpacing.medium) {
                MainPhotoThumbnail(photoID: nil)
                Text("Filler Entry \(index)").curatrText(.rowTitle)
                Spacer(minLength: 0)
            }
        }
    }
}

/// The hero header for a variant other than Today: image, Name (where the variant puts it), owner,
/// description and moderation banner. `nameScrolledAway` turns true once the Name has gone under
/// the nav bar, whose bottom edge is `barBottom` in global space.
struct ListHeroHeader: View {
    let variant: ListHeroVariant
    let details: ListDetails
    let owner: ProfileSummary?
    let moderationNotice: ModerationNotice?
    let barBottom: CGFloat
    @Binding var nameScrolledAway: Bool
    let onOpenPhoto: (() -> Void)?
    @AppStorage(ListHeroVariant.samplePhotoKey) private var usesSamplePhoto = true

    var body: some View {
        switch variant {
        case .today: EmptyView()
        case .fullBleed: fullBleed
        case .poster: poster
        case .card: card
        }
    }

    // MARK: A · Full-bleed

    private var fullBleed: some View {
        VStack(alignment: .leading, spacing: 0) {
            photoButton {
                image(symbolSize: 72)
                    .frame(height: 340)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .stretchesOnPull(height: 340)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(CuratrColor.border).frame(height: 1) }
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text(details.name)
                    .font(.custom("Muli-Bold", size: 30, relativeTo: .largeTitle))
                    .foregroundStyle(CuratrColor.black)
                    .multilineTextAlignment(.leading)
                    .tracksScrollingAway(under: barBottom, into: $nameScrolledAway)
                ownerLink(color: CuratrColor.black)
                description(alignment: .leading)
                banner
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.top, CuratrSpacing.large)
            .padding(.bottom, CuratrSpacing.large)
        }
    }

    // MARK: B · Poster

    private var poster: some View {
        VStack(alignment: .leading, spacing: 0) {
            photoButton {
                image(symbolSize: 96)
                    .frame(height: 460)
                    .frame(maxWidth: .infinity)
                    .parallax()
                    .clipped()
                    .stretchesOnPull(height: 460)
                    .overlay {
                        LinearGradient(
                            colors: [.black.opacity(0), .black.opacity(0.65)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)
                    }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    Text(details.name)
                        .font(.custom("Muli-Bold", size: 32, relativeTo: .largeTitle))
                        .foregroundStyle(CuratrColor.white)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
                        .tracksScrollingAway(under: barBottom, into: $nameScrolledAway)
                    ownerLink(color: CuratrColor.white)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.bottom, CuratrSpacing.large)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(CuratrColor.border).frame(height: 1) }
            if !details.description.isEmpty || moderationNotice != nil {
                VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                    description(alignment: .leading)
                    banner
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.large)
            }
            Spacer().frame(height: CuratrSpacing.large)
        }
    }

    // MARK: C · Card

    private var card: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            photoButton {
                image(symbolSize: 64)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
                    .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
            }
            .padding(.bottom, CuratrSpacing.small)
            ownerLink(color: CuratrColor.black)
            description(alignment: .leading)
            banner
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, CuratrSpacing.medium)
    }

    // MARK: Pieces

    /// The List's icon at hero size. A symbol List shows its symbol on its card colour; one with no
    /// icon at all shows the card colour bare, not the "+" placeholder, which reads as an action.
    /// Laid over a clear frame, so a photo cropped to fill takes the size it's given rather than
    /// widening the page to its own.
    private func image(symbolSize: CGFloat) -> some View {
        Color.clear
            .overlay { imageContent(symbolSize: symbolSize) }
            .clipped()
    }

    @ViewBuilder
    private func imageContent(symbolSize: CGFloat) -> some View {
        if usesSamplePhoto {
            ListHeroSamplePhoto()
        } else if details.icon == nil {
            Rectangle().fill(details.cardColor.color)
        } else {
            ListIconView(icon: details.icon, cardColor: details.cardColor, fontColor: details.fontColor, symbolSize: symbolSize)
        }
    }

    @ViewBuilder
    private func photoButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        if let onOpenPhoto {
            Button(action: onOpenPhoto, label: label)
                .buttonStyle(.plain)
                .accessibilityLabel("Open List photo")
        } else {
            label()
        }
    }

    @ViewBuilder
    private func ownerLink(color: Color) -> some View {
        if let owner {
            NavigationLink(value: ProfileRoute(handle: owner.handle)) {
                HStack(spacing: CuratrSpacing.xs) {
                    Text("by \(owner.name)")
                        .curatrText(.control, color: color)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(color.opacity(0.7))
                }
            }
            .buttonStyle(.curatr)
        }
    }

    @ViewBuilder
    private func description(alignment: TextAlignment) -> some View {
        if !details.description.isEmpty {
            Text(details.description)
                .curatrText(.body, color: CuratrColor.gray)
                .multilineTextAlignment(alignment)
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let moderationNotice {
            ModerationBanner(notice: moderationNotice)
                .padding(.top, CuratrSpacing.small)
        }
    }
}

private extension View {
    /// Pulling the page down past its top grows this from its foot, so no gap opens above it.
    func stretchesOnPull(height: CGFloat) -> some View {
        visualEffect { content, proxy in
            let pull = max(0, proxy.frame(in: .scrollView).minY)
            return content
                .scaleEffect((height + pull) / height, anchor: .bottom)
        }
    }

    /// Scrolls at a little over half the page's speed, so the image lingers as the page moves up.
    func parallax() -> some View {
        visualEffect { content, proxy in
            let scrolled = max(0, -proxy.frame(in: .scrollView).minY)
            return content.offset(y: scrolled * 0.45)
        }
    }

    func tracksScrollingAway(under barBottom: CGFloat, into flag: Binding<Bool>) -> some View {
        onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < barBottom } action: { flag.wrappedValue = $0 }
    }
}

#if DEBUG
/// The floating switcher: ‹ variant › — high-contrast and plainly not part of the design.
struct ListHeroPrototypeSwitcher: View {
    @Binding var variant: ListHeroVariant
    @AppStorage(ListHeroVariant.samplePhotoKey) private var usesSamplePhoto = true
    @AppStorage(ListHeroVariant.fillerKey) private var showsFiller = true

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(variant.label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 116)
            Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
            toggle("photo", isOn: $usesSamplePhoto)
            toggle("rows", isOn: $showsFiller)
        }
        .foregroundStyle(.yellow)
        .padding(.horizontal, CuratrSpacing.small)
        .padding(.vertical, CuratrSpacing.xs)
        .background(Capsule().fill(.black))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
        .accessibilityIdentifier("listHeroPrototypeSwitcher")
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .foregroundStyle(isOn.wrappedValue ? .black : .yellow)
                .background(Capsule().fill(isOn.wrappedValue ? .yellow : .clear))
        }
    }

    private func step(_ by: Int) {
        let all = ListHeroVariant.allCases
        let index = all.firstIndex(of: variant)!
        variant = all[(index + by + all.count) % all.count]
    }
}
#endif
