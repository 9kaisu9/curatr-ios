import SwiftUI

extension View {
    /// Presents `content` as a Curatr sheet (ADR-0012), the one way a screen presents a sheet: on
    /// a cream ground, never glass, its top corners rounded to the theme's sheet radius with a
    /// border along them, and — at any partial height — Curatr's own grabber in place of the system's.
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
        modifier(CuratrSheetPresentation(detents: detents))
    }
}

private struct CuratrSheetPresentation: ViewModifier {
    let detents: Set<PresentationDetent>

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        // Above the content, in room of its own, so it never sits on a header's title or ×.
        VStack(spacing: 0) {
            if CuratrSheetGrabber.shows(for: detents) { CuratrSheetGrabber() }
            content
        }
        // On Curatr's own ground, whatever the screen it's over (`CuratrPage`), and dark in dark mode
        // over a List's content too, which stays light (`curatrLightContent()`).
        .curatrPage(.standard)
        .curatrSurroundings()
        // Over the content rather than in the background, which the content's own cream would
        // cover.
        .curatrBorder(literal: TopRoundedBorder(radius: drawing.sheetRadius))
        .presentationDetents(detents)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(drawing.sheetRadius)
        .presentationBackground(CuratrColor.background)
    }
}

/// A sheet's border: a rounded-rectangle outline missing its bottom edge, which shouldn't draw a
/// line across the sheet's bottom (it doesn't separate anything; the sheet ends there). Its corners
/// are the theme's sheet radius, which the system takes as a number, so it isn't a role's shape.
private struct TopRoundedBorder: InsettableShape {
    var radius: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> TopRoundedBorder {
        TopRoundedBorder(radius: radius, inset: inset + amount)
    }

    func path(in fullRect: CGRect) -> Path {
        // Inset at the sides and top only: the open bottom ends at the sheet's foot.
        let rect = CGRect(
            x: fullRect.minX + inset,
            y: fullRect.minY + inset,
            width: fullRect.width - 2 * inset,
            height: fullRect.height - inset
        )
        let radius = max(0, radius - inset)
        return openPath(in: rect, radius: radius)
    }

    private func openPath(in rect: CGRect, radius: CGFloat) -> Path {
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

/// The handle a partial-height sheet is dragged by: a short `faint` capsule, Curatr's in place
/// of the system's.
struct CuratrSheetGrabber: View {
    /// Any height short of full makes a sheet partial — one that sits at a single partial height
    /// as much as one that resizes.
    static func shows(for detents: Set<PresentationDetent>) -> Bool {
        detents.contains { $0 != .large }
    }

    var body: some View {
        Color.clear
            .frame(width: 36, height: 5)
            .curatrShape(.indicator, fill: CuratrColor.faint, border: nil)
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
