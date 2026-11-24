import SwiftUI

/// The row of capsule dots marking which page of a multi-page List flow is showing — a fixed
/// overlay shared by create and edit, in the room each page's `listFlowBar` leaves above its own
/// `CreateListPageActions` row.
struct ListFlowPageIndicator: View {
    static let dotHeight: CGFloat = 10

    let pageCount: Int
    let currentPage: Int

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            ForEach(0..<pageCount, id: \.self) { index in
                Color.clear
                    .frame(width: index == currentPage ? 24 : 10, height: Self.dotHeight)
                    .curatrShape(.indicator, fill: index == currentPage ? CuratrColor.tintedSurface : CuratrColor.faint)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: currentPage)
    }
}


extension View {
    /// A List flow page's bottom bar: its `CreateListPageActions` row, with room above it for the
    /// shared `ListFlowPageIndicator`, which the flow places `CreateListPageActions.height +
    /// CuratrSpacing.small` up from the bottom. Opaque, so the page's scroll view ends at its top.
    func listFlowBar() -> some View {
        padding(.top, CuratrSpacing.medium + ListFlowPageIndicator.dotHeight + CuratrSpacing.small)
            .background(CuratrColor.background)
    }
}
