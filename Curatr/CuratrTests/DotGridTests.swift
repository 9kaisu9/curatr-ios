import SwiftUI
import XCTest
@testable import Curatr

/// The halftone dots on a List's symbol band (#275): one dot centred in each square of the grid.
final class DotGridTests: XCTestCase {
    func testOneDotSitsCentredInEachSquareOfTheGrid() {
        let grid = DotGrid(diameter: 4, spacing: 10)
        let dots = ellipses(in: grid.path(in: CGRect(x: 0, y: 0, width: 30, height: 20)))

        XCTAssertEqual(dots, [
            CGRect(x: 3, y: 3, width: 4, height: 4),
            CGRect(x: 13, y: 3, width: 4, height: 4),
            CGRect(x: 23, y: 3, width: 4, height: 4),
            CGRect(x: 3, y: 13, width: 4, height: 4),
            CGRect(x: 13, y: 13, width: 4, height: 4),
            CGRect(x: 23, y: 13, width: 4, height: 4),
        ])
    }

    /// A part-square at the edge still gets its dot, so the grid runs right to the band's edge.
    func testTheGridCoversAPartSquareAtTheEdge() {
        let grid = DotGrid(diameter: 4, spacing: 10)
        let dots = ellipses(in: grid.path(in: CGRect(x: 0, y: 0, width: 25, height: 8)))

        XCTAssertEqual(dots.map(\.midX), [5, 15, 25])
    }

    func testTheGridStartsAtTheRectsOrigin() {
        let grid = DotGrid(diameter: 2, spacing: 10)
        let dots = ellipses(in: grid.path(in: CGRect(x: 100, y: 50, width: 10, height: 10)))

        XCTAssertEqual(dots, [CGRect(x: 104, y: 54, width: 2, height: 2)])
    }

    func testAListsBandIsSmallDotsOnATenPointSquare() {
        XCTAssertEqual(ListHeader.bandDots.diameter, 3.5)
        XCTAssertEqual(ListHeader.bandDots.spacing, 10)
    }

    /// Each closed subpath's bounding box, in drawing order.
    private func ellipses(in path: Path) -> [CGRect] {
        var rects: [CGRect] = []
        var current = Path()
        path.forEach { element in
            switch element {
            case let .move(to: point):
                if !current.isEmpty { rects.append(current.boundingRect) }
                current = Path()
                current.move(to: point)
            case let .line(to: point):
                current.addLine(to: point)
            case let .quadCurve(to: point, control: control):
                current.addQuadCurve(to: point, control: control)
            case let .curve(to: point, control1: c1, control2: c2):
                current.addCurve(to: point, control1: c1, control2: c2)
            case .closeSubpath:
                current.closeSubpath()
            }
        }
        if !current.isEmpty { rects.append(current.boundingRect) }
        // An ellipse's curves land a hair off its box; round that away.
        func hundredths(_ value: CGFloat) -> CGFloat { (value * 100).rounded() / 100 }
        return rects.map { CGRect(x: hundredths($0.minX), y: hundredths($0.minY), width: hundredths($0.width), height: hundredths($0.height)) }
    }
}
