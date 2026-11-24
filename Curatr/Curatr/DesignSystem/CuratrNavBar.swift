import SwiftUI

/// A pushed screen's header, drawn by Curatr in place of the system navigation bar (ADR-0012): a
/// bordered icon back button on the left, the screen's title centred, its own actions on the
/// right, on the screen's own ground with no divider below until content scrolls under it
/// (`curatrScrollEdgeLine`, on the screen's scroll view) — the same shape as `CuratrModalHeader`,
/// so a pushed screen and a sheet read as one family.
///
/// Applied with `.curatrNavBar(_:trailing:)`, which also hides the system bar. The title is
/// centred on the screen whatever sits either side of it, when it fits; a longer one moves over to
/// use the room by the narrower side, then shrinks to as little as 70% of its size, and only then
/// truncates.
///
/// `isFloating` is for a screen that already shows its title large in its content — an Entry's
/// Name: the bar leaves the title out and draws no ground of its own, so only its buttons float
/// over the screen, and the content scrolls up beneath them to the top of the screen. The content
/// still starts below them, unless it ignores the top safe area to run up under the status bar too
/// (a List's photo). `isRevealed` gives a floating bar its title, ground and bottom line back, for
/// once that large title has scrolled up under it.
///
/// Swipe-back: hiding the system bar turns the edge-swipe pop off, so `.curatrNavBar` puts an
/// `InteractivePopGesture` behind the screen to turn it back on for its stack. A screen that must not be left mid-edit still says so with
/// `.navigationBarBackButtonHidden(true)`, which keeps the gesture off just as it did with the
/// system bar.
struct CuratrNavBar<Leading: View, Trailing: View>: View {
    let title: String
    var isFloating = false
    var isRevealed = false
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @Environment(\.curatrPage) private var page
    @State private var leadingWidth: CGFloat = 0
    @State private var trailingWidth: CGFloat = 0

    var body: some View {
        ZStack {
            ViewThatFits(in: .horizontal) {
                // Clear of whichever side is wider, so the title is centred on the screen
                // rather than in whatever room the two sides leave it…
                titleText
                    .padding(.horizontal, max(leadingWidth, trailingWidth) + CuratrSpacing.small)
                // …unless that would cut it short: then it takes all the room between them, and
                // shrinks to fit that before it truncates.
                titleText
                    .minimumScaleFactor(0.7)
                    .padding(.leading, leadingWidth + CuratrSpacing.small)
                    .padding(.trailing, trailingWidth + CuratrSpacing.small)
            }
            .opacity(showsTitle ? 1 : 0)
            .accessibilityHidden(!showsTitle)
            HStack(spacing: CuratrSpacing.small) {
                HStack(spacing: CuratrSpacing.small) { leading }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { leadingWidth = $0 }
                Spacer(minLength: 0)
                HStack(spacing: CuratrSpacing.small) { trailing }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { trailingWidth = $0 }
            }
        }
        .frame(minHeight: CuratrIconFace.size)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.small)
        .padding(.bottom, CuratrSpacing.medium)
        .background((showsTitle ? page.background : Color.clear).ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) {
            // A pinned bar's line is its scroll view's (`curatrScrollEdgeLine`); a floating bar's
            // content runs on up under it, so a revealed one draws its own.
            if isFloating {
                Rectangle()
                    .fill(CuratrColor.border)
                    .frame(height: 1)
                    .opacity(isRevealed ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isRevealed)
    }

    private var showsTitle: Bool { !isFloating || isRevealed }

    private var titleText: some View {
        Text(title)
            .curatrText(.modalTitle)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The nav bar's default leading slot: a chevron that pops this screen off its stack.
struct CuratrBackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CuratrIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") { dismiss() }
    }
}

extension View {
    /// Puts a `CuratrNavBar` over this pushed screen, with the back button on the left, and hides
    /// the system navigation bar.
    func curatrNavBar<Trailing: View>(
        _ title: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        curatrNavBar(title, leading: { CuratrBackButton() }, trailing: trailing)
    }

    /// Puts a `CuratrNavBar` over this pushed screen with its own leading slot in place of the back
    /// button — Cancel, while an edit is open — and hides the system navigation bar.
    func curatrNavBar<Leading: View, Trailing: View>(
        _ title: String,
        isFloating: Bool = false,
        isRevealed: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        let bar = CuratrNavBar(title: title, isFloating: isFloating, isRevealed: isRevealed, leading: leading, trailing: trailing)
        return Group {
            if isFloating {
                // An inset rather than a row above: a scroll view starts its content below the bar
                // but scrolls it on up beneath it.
                self
                    .frame(maxHeight: .infinity)
                    .safeAreaInset(edge: .top, spacing: 0) { bar }
            } else {
                VStack(spacing: 0) {
                    bar
                    self.frame(maxHeight: .infinity)
                }
            }
        }
        .background { InteractivePopGesture().frame(width: 0, height: 0) }
        .toolbar(.hidden, for: .navigationBar)
    }
}

#Preview {
    NavigationStack {
        NavigationLink("Open", value: 1)
            .navigationDestination(for: Int.self) { _ in
                Text("A pushed screen")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(CuratrColor.background)
                    .curatrNavBar("Padella, Borough Market") {
                        CuratrIconButton(systemImage: "line.3.horizontal.decrease", accessibilityLabel: "Sort and Filter") {}
                        CuratrIconButton(systemImage: "plus", accessibilityLabel: "Add Entry") {}
                    }
            }
    }
}

