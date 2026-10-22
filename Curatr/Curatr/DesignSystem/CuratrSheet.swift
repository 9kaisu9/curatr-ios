import SwiftUI

extension View {
    /// Presents `content` as a Curatr sheet (ADR-0012), the one way a screen presents a sheet: on
    /// a cream ground, never glass, its top corners rounded to Curatr's 25pt with a 1px black edge
    /// along them, and — at any partial height — Curatr's own grabber in place of the system's.
    /// The system's own sheets — share, Photos, camera, StoreKit — stay as they are.
    /// What's inside brings its own `CuratrModalHeader`, as every titled sheet does.
    ///
    /// `detents` are the heights it can sit at, full height unless a caller asks for less.
    func curatrSheet<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = [.large],
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            // In a stack that's always there, so a sheet whose content is momentarily empty — an
            // `if let` not yet satisfied — is still presented in Curatr's style, not the system's.
            ZStack { content() }.curatrSheetPresentation(detents: detents)
        }
    }

    /// `curatrSheet(isPresented:)` for a sheet about `item` while it's set.
    func curatrSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        detents: Set<PresentationDetent> = [.large],
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in
            ZStack { content(item) }.curatrSheetPresentation(detents: detents)
        }
    }

    fileprivate func curatrSheetPresentation(detents: Set<PresentationDetent>) -> some View {
        // Above the content, in room of its own, so it never sits on a header's title or ×.
        VStack(spacing: 0) {
            if CuratrSheetGrabber.shows(for: detents) { CuratrSheetGrabber() }
            self
        }
        // Over the content rather than in the background, which the content's own cream would
        // cover.
        .overlay {
            TopRoundedBorder(radius: CuratrRadius.large)
                .stroke(CuratrColor.border, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(CuratrRadius.large)
        .presentationBackground(CuratrColor.background)
    }
}

/// A sheet's 1px black edge: a rounded-rectangle outline missing its bottom edge, which shouldn't
/// draw a line across the sheet's bottom (it doesn't separate anything; the sheet ends there).
private struct TopRoundedBorder: Shape {
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(
            center: CGPoint(x: rect.minX + radius, y: rect.minY + radius),
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(
            center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius),
            radius: radius,
            startAngle: .degrees(270),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

/// The handle a partial-height sheet is dragged by: a short `lightGray` capsule, Curatr's in place
/// of the system's.
struct CuratrSheetGrabber: View {
    /// Any height short of full makes a sheet partial — one that sits at a single partial height
    /// as much as one that resizes.
    static func shows(for detents: Set<PresentationDetent>) -> Bool {
        detents.contains { $0 != .large }
    }

    var body: some View {
        Capsule()
            .fill(CuratrColor.lightGray)
            .frame(width: 36, height: 5)
            .padding(.top, CuratrSpacing.small)
            .accessibilityHidden(true)
    }
}

#Preview {
    @Previewable @State var isFull = true
    @Previewable @State var isPartial = false
    VStack(spacing: CuratrSpacing.medium) {
        CuratrPillButton(title: "Full height") { isFull = true }
        CuratrPillButton(title: "Partial height", filled: false) { isPartial = true }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CuratrColor.background)
    .curatrSheet(isPresented: $isFull) {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Sort & Filter") { isFull = false }
            Spacer()
        }
    }
    .curatrSheet(isPresented: $isPartial, detents: [.medium, .large]) {
        Text("A partial-height sheet")
            .curatrText(.body)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
