import SwiftUI

/// The row of capsule dots marking which page of a multi-page List flow is showing — a fixed
/// overlay shared by create and edit, floating above each page's own `CreateListPageActions` row.
struct ListFlowPageIndicator: View {
    let pageCount: Int
    let currentPage: Int

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == currentPage ? CuratrColor.tintedSurface : CuratrColor.faint)
                    .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                    .frame(width: index == currentPage ? 24 : 10, height: 10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: currentPage)
    }
}

