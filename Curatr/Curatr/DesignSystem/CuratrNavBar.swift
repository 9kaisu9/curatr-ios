import SwiftUI

/// A pushed screen's header, drawn by Curatr in place of the system navigation bar (ADR-0012): a
/// bordered circle back button on the left, the screen's title centred, its own actions on the
/// right, on the screen's own ground with no divider below — the same shape as `CuratrModalHeader`,
/// so a pushed screen and a sheet read as one family.
///
/// Applied with `.curatrNavBar(_:trailing:)`, which also hides the system bar. The title is
/// centred on the screen whatever sits either side of it, when it fits; a longer one moves over to
/// use the room by the narrower side, and only then truncates.
///
/// `isTitleShown` false hides the title for a screen that already shows it large in its content —
/// an Entry's Name — and fades it in as that scrolls up under the bar.
///
/// Swipe-back: hiding the system bar turns the edge-swipe pop off, so `.curatrNavBar` puts an
/// `InteractivePopGesture` behind the screen to turn it back on for its stack. A screen that must not be left mid-edit still says so with
/// `.navigationBarBackButtonHidden(true)`, which keeps the gesture off just as it did with the
/// system bar.
struct CuratrNavBar<Leading: View, Trailing: View>: View {
    let title: String
    var isTitleShown = true
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @State private var leadingWidth: CGFloat = 0
    @State private var trailingWidth: CGFloat = 0

    var body: some View {
        ZStack {
            ViewThatFits(in: .horizontal) {
                // Clear of whichever side is wider, so the title is centred on the screen
                // rather than in whatever room the two sides leave it…
                titleText
                    .padding(.horizontal, max(leadingWidth, trailingWidth) + CuratrSpacing.small)
                // …unless that would cut it short: then it takes all the room between them.
                titleText
                    .padding(.leading, leadingWidth + CuratrSpacing.small)
                    .padding(.trailing, trailingWidth + CuratrSpacing.small)
            }
            .opacity(isTitleShown ? 1 : 0)
            .offset(y: isTitleShown ? 0 : 6)
            .accessibilityHidden(!isTitleShown)
            HStack(spacing: CuratrSpacing.small) {
                HStack(spacing: CuratrSpacing.small) { leading }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { leadingWidth = $0 }
                Spacer(minLength: 0)
                HStack(spacing: CuratrSpacing.small) { trailing }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { trailingWidth = $0 }
            }
        }
        .frame(minHeight: CuratrIconCircle.diameter)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.small)
        .padding(.bottom, CuratrSpacing.medium)
        .background(CuratrColor.background.ignoresSafeArea(edges: .top))
    }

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
        isTitleShown: Bool = true,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        VStack(spacing: 0) {
            CuratrNavBar(title: title, isTitleShown: isTitleShown, leading: leading, trailing: trailing)
            self.frame(maxHeight: .infinity)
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

