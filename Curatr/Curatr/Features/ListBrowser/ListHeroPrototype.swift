import SwiftUI

// PROTOTYPE — throwaway, lives only on kaisu/prototype-list-hero. Never merge.
//
// Question: how should a List's screen give its main image more weight — where do the List's Name
// and description go, and how does the screen behave as the Entries scroll under the nav bar?
//
// Round 1 (a63209f) tried Today / Full-bleed / Poster / Card. Verdict: Full-bleed, with Poster's
// parallax. Round 2 asks what that screen does for a List with no photo — only a symbol, or no
// icon at all. With a photo, both round-2 variants are the same:
//
//   Today          — as shipped, for comparison.
//   A · Band       — no photo: a shorter full-width band of the List's card colour, its symbol large
//                    in the middle; the bar floats over it as over a photo.
//   A · Tile       — no photo: no band. A big bordered tile of the symbol above the Name, all
//                    left-aligned like A; the bar floats on the plain ground.
//
// Either way, a List with no icon at all leads with its Name. The bar's buttons float until the
// Name scrolls under them, then the bar takes its ground, title and line back. The photo scrolls
// at a little over half the page's speed (parallax) and stretches on pull.
//
// The switcher's "img" stands a look in for every List's own icon — the fakes have none — and
// "rows" pads the list out with filler to scroll through.

enum ListHeroVariant: String, CaseIterable {
    case today, band, tile

    var label: String {
        switch self {
        case .today: "Today"
        case .band: "A · Band"
        case .tile: "A · Tile"
        }
    }

    /// Whether the nav bar floats, its title coming back once the Name scrolls away.
    var floatsBar: Bool { self != .today }

    static let storageKey = "prototype.listHeroVariant.2"
    static let lookKey = "prototype.listHeroLook"
    static let fillerKey = "prototype.listHeroFiller"
}

/// What the switcher stands in for the List's icon.
enum ListHeroLook: String, CaseIterable {
    case photo, symbol, darkSymbol, whiteSymbol, none

    var label: String {
        switch self {
        case .photo: "photo"
        case .symbol: "symbol"
        case .darkSymbol: "dark"
        case .whiteSymbol: "white"
        case .none: "none"
        }
    }

    var icon: ListIcon? {
        switch self {
        case .photo: nil
        case .symbol, .darkSymbol, .whiteSymbol: .symbol(name: "cup.and.saucer")
        case .none: nil
        }
    }

    var cardColor: ListColor {
        switch self {
        case .symbol: .teal
        case .darkSymbol: ListColor(hex: "#2F3E46")!
        default: .defaultCard
        }
    }
    var fontColor: ListColor { self == .darkSymbol ? .white : .defaultFont }

    /// Whether the status bar's clock and battery go white: over a dark top to the photo, or a
    /// dark card colour. Black over anything light — a white card, a bright sky, the ground.
    var wantsWhiteStatusBar: Bool {
        switch self {
        case .photo: Self.samplePhotoTopLuminance < 0.6
        case .symbol, .darkSymbol, .whiteSymbol: cardColor.luminance < 0.6
        case .none: false
        }
    }

    /// How bright the strip of the sample photo that sits under the status bar is, 0–1. A real
    /// photo would be measured the same way once it has loaded.
    static let samplePhotoTopLuminance: Double = {
        guard let image = UIImage(named: "PrototypeListHeroSample"), let cg = image.cgImage else { return 1 }
        let ci = CIImage(cgImage: cg)
        let strip = CGRect(x: 0, y: ci.extent.height * 0.82, width: ci.extent.width, height: ci.extent.height * 0.18)
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: strip)]),
              let output = filter.outputImage else { return 1 }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        return luminance(Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
    }()

    static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }
}

extension ListColor {
    var luminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return ListHeroLook.luminance(r, g, b)
    }
}

/// The look's picture, filling whatever frame it's given: the sample photo cropped to fill, or the
/// symbol on its card colour.
struct ListHeroLookFill: View {
    let look: ListHeroLook
    var symbolSize: CGFloat = 32

    var body: some View {
        if look == .photo {
            Color.clear
                .overlay {
                    Image("PrototypeListHeroSample")
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        } else {
            ListIconView(icon: look.icon, cardColor: look.cardColor, fontColor: look.fontColor, symbolSize: symbolSize)
        }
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

/// The header for A: photo, band or tile, then the Name, owner, description and moderation banner.
/// `nameScrolledAway` turns true once the Name has gone under the nav bar, whose bottom edge is
/// `barBottom` in global space.
struct ListHeroHeader: View {
    let variant: ListHeroVariant
    let details: ListDetails
    let owner: ProfileSummary?
    let moderationNotice: ModerationNotice?
    let barBottom: CGFloat
    @Binding var nameScrolledAway: Bool
    let onOpenPhoto: (() -> Void)?
    @AppStorage(ListHeroVariant.lookKey) private var look: ListHeroLook = .photo

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch look {
            case .photo:
                fullBleed(height: 340) {
                    ListHeroLookFill(look: look)
                        .overlay(alignment: .top) { statusBarScrim }
                }
                titleBlock(top: CuratrSpacing.large)
            case .symbol, .darkSymbol, .whiteSymbol:
                if variant == .band {
                    // The symbol centred in what shows below the bar, not in the whole band.
                    fullBleed(height: barBottom + 160) {
                        Rectangle()
                            .fill(look.cardColor.color)
                            .overlay {
                                ListIconView(icon: look.icon, cardColor: look.cardColor, fontColor: look.fontColor, symbolSize: 72)
                                    .padding(.top, barBottom)
                            }
                    }
                    titleBlock(top: CuratrSpacing.large)
                } else {
                    tile
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                        .padding(.top, barBottom + CuratrSpacing.small)
                    titleBlock(top: CuratrSpacing.large)
                }
            case .none:
                titleBlock(top: barBottom + CuratrSpacing.small)
            }
        }
    }

    // MARK: Pieces

    /// Edge to edge and up under the status bar, scrolling slower than the page and stretching
    /// when it's pulled down.
    private func fullBleed<Fill: View>(height: CGFloat, @ViewBuilder fill: () -> Fill) -> some View {
        photoButton {
            fill()
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .parallax()
                .clipped()
                .stretchesOnPull(height: height)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(CuratrColor.border).frame(height: 1) }
    }

    /// A faint fade behind the status bar, towards whichever of black or white its text isn't, so
    /// a photo that's mixed up there can't swallow the clock.
    private var statusBarScrim: some View {
        LinearGradient(
            colors: [(look.wantsWhiteStatusBar ? Color.black.opacity(0.35) : Color.white.opacity(0.5)), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: barBottom)
        .allowsHitTesting(false)
    }

    private var tile: some View {
        ListHeroLookFill(look: look, symbolSize: 52)
            .frame(width: 112, height: 112)
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
    }

    private func titleBlock(top: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(details.name)
                .font(.custom("Muli-Bold", size: 30, relativeTo: .largeTitle))
                .foregroundStyle(CuratrColor.black)
                .multilineTextAlignment(.leading)
                .tracksScrollingAway(under: barBottom, into: $nameScrolledAway)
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
        .padding(.top, top)
        .padding(.bottom, CuratrSpacing.large)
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
}

private extension View {
    /// Pulling the page down past its top grows this from its foot, so no gap opens above it.
    func stretchesOnPull(height: CGFloat) -> some View {
        visualEffect { content, proxy in
            let pull = max(0, proxy.frame(in: .scrollView).minY)
            return content.scaleEffect((height + pull) / height, anchor: .bottom)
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

/// Sets the clock and battery black or white. SwiftUI only offers that through the system nav
/// bar, which Curatr hides, so this wraps the window's root view controller in one that answers
/// for the status bar itself.
enum PrototypeStatusBar {
    private final class Container: UIViewController {
        var style: UIStatusBarStyle = .darkContent {
            didSet { setNeedsStatusBarAppearanceUpdate() }
        }
        override var preferredStatusBarStyle: UIStatusBarStyle { style }
        override var childForStatusBarStyle: UIViewController? { nil }
    }

    /// Wraps the root once, at launch — swapping it later, under a screen, makes SwiftUI see that
    /// screen disappear and appear again.
    @MainActor
    static func install() {
        set(white: false)
    }

    @MainActor
    static func set(white: Bool) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first, let root = window.rootViewController else { return }
        let container: Container
        if let existing = root as? Container {
            container = existing
        } else {
            container = Container()
            window.rootViewController = container
            container.addChild(root)
            root.view.frame = container.view.bounds
            root.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.view.addSubview(root.view)
            root.didMove(toParent: container)
        }
        container.style = white ? .lightContent : .darkContent
    }
}

#if DEBUG
/// The floating switcher: ‹ variant › img rows — high-contrast and plainly not part of the design.
struct ListHeroPrototypeSwitcher: View {
    @Binding var variant: ListHeroVariant
    @AppStorage(ListHeroVariant.lookKey) private var look: ListHeroLook = .photo
    @AppStorage(ListHeroVariant.fillerKey) private var showsFiller = true

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { variant = step(variant, by: -1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(variant.label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 84)
            Button { variant = step(variant, by: 1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
            chip("img:\(look.label)", isOn: true) { look = step(look, by: 1) }
            chip("rows", isOn: showsFiller) { showsFiller.toggle() }
        }
        .foregroundStyle(.yellow)
        .padding(.horizontal, CuratrSpacing.small)
        .padding(.vertical, CuratrSpacing.xs)
        .background(Capsule().fill(.black))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
        .accessibilityIdentifier("listHeroPrototypeSwitcher")
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .foregroundStyle(isOn ? .black : .yellow)
                .background(Capsule().fill(isOn ? .yellow : .clear))
        }
    }

    private func step<T: CaseIterable & Equatable>(_ value: T, by: Int) -> T where T.AllCases == [T] {
        let all = T.allCases
        let index = all.firstIndex(of: value)!
        return all[(index + by + all.count) % all.count]
    }
}
#endif
