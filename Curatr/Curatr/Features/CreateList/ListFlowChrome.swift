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
                    .fill(index == currentPage ? CuratrColor.primary : CuratrColor.lightGray)
                    .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                    .frame(width: index == currentPage ? 24 : 10, height: 10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: currentPage)
    }
}

/// A rounded-rectangle outline missing its bottom edge — used for a multi-page List flow's own
/// border, which shouldn't draw a line across the sheet's bottom (it doesn't separate anything;
/// the sheet ends there).
struct TopRoundedBorder: Shape {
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
