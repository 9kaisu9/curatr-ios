import SwiftUI
import UIKit

/// A pushed screen's header, drawn by Curatr in place of the system navigation bar (ADR-0012): a
/// bordered circle back button on the left, the screen's title centred, its own actions on the
/// right, and a 1px divider below — the same shape as `CuratrModalHeader`, so a pushed screen and a
/// sheet read as one family.
///
/// Applied with `.curatrNavBar(_:trailing:)`, which also hides the system bar. The title stays
/// centred on the screen whatever sits either side of it, truncating before it would crowd them.
///
/// Swipe-back: hiding the system bar turns the edge-swipe pop off, so `UINavigationController`
/// below turns it back on. A screen that must not be left mid-edit still says so with
/// `.navigationBarBackButtonHidden(true)`, which keeps the gesture off just as it did with the
/// system bar.
struct CuratrNavBar<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @State private var leadingWidth: CGFloat = 0
    @State private var trailingWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .curatrText(.modalTitle)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    // Clear of whichever side is wider, so the title is centred on the screen
                    // rather than in whatever room the two sides leave it.
                    .padding(.horizontal, max(leadingWidth, trailingWidth) + CuratrSpacing.small)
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
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
        }
        .background(CuratrColor.background.ignoresSafeArea(edges: .top))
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
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        VStack(spacing: 0) {
            CuratrNavBar(title: title, leading: leading, trailing: trailing)
            self.frame(maxHeight: .infinity)
        }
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

/// Hiding the system navigation bar leaves the interactive pop gesture without the delegate that
/// lets it begin, so the edge-swipe "back" silently stops working on every `CuratrNavBar` screen.
/// Every navigation controller in the app becomes that delegate instead: the swipe may begin
/// whenever there's a screen to go back to, unless that screen hides its back button — Entry
/// detail mid-edit, where leaving is Cancel's job.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === interactivePopGestureRecognizer else { return true }
        return viewControllers.count > 1 && topViewController?.navigationItem.hidesBackButton != true
    }

    /// A drag in from the edge is back before it's anything else — over Pick on map's map, whose
    /// own pan would otherwise take it. Only an edge touch keeps others waiting: anywhere else the
    /// pop gesture fails at once.
    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === interactivePopGestureRecognizer
    }
}
