import SwiftUI

/// A halftone grid of round dots, one centred in each `spacing`-square from the rect's top-left
/// corner, a part-square at the far edges included, so the dots run right out to them: a printed,
/// halftone look, as on a List's symbol band (`ListHeader`).
struct DotGrid: Shape {
    var diameter: CGFloat
    var spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard spacing > 0, diameter > 0 else { return path }
        let columns = Int((rect.width / spacing).rounded(.up))
        let rows = Int((rect.height / spacing).rounded(.up))
        for row in 0 ..< rows {
            for column in 0 ..< columns {
                let center = CGPoint(
                    x: rect.minX + (CGFloat(column) + 0.5) * spacing,
                    y: rect.minY + (CGFloat(row) + 0.5) * spacing
                )
                path.addEllipse(in: CGRect(
                    x: center.x - diameter / 2,
                    y: center.y - diameter / 2,
                    width: diameter,
                    height: diameter
                ))
            }
        }
        return path
    }
}
