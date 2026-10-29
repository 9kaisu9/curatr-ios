import UIKit
import XCTest
@testable import Curatr

final class StatusBarColorTests: XCTestCase {
    func testBlackOverLightAndWhiteOverDark() {
        XCTAssertEqual(StatusBarColor.over(luminance: 1), .black)
        XCTAssertEqual(StatusBarColor.over(luminance: 0), .white)
    }

    /// Black and white read equally well at a relative luminance of about 0.18; either side, the
    /// better one wins.
    func testTheCrossoverIsWhereBothContrastsMeet() {
        XCTAssertEqual(StatusBarColor.over(luminance: 0.17), .white)
        XCTAssertEqual(StatusBarColor.over(luminance: 0.19), .black)
    }

    /// The default white card, and light presets like teal, take black; a dark card takes white.
    func testACardColourPicksBlackOrWhite() {
        XCTAssertEqual(StatusBarColor.over(luminance: ListColor.defaultCard.luminance), .black)
        XCTAssertEqual(StatusBarColor.over(luminance: ListColor.teal.luminance), .black)
        XCTAssertEqual(StatusBarColor.over(luminance: ListColor.black.luminance), .white)
        XCTAssertEqual(StatusBarColor.over(luminance: ListColor(hex: "#2F3E46")!.luminance), .white)
    }

    func testListColourLuminanceRunsFromBlackToWhite() {
        XCTAssertEqual(ListColor.black.luminance, 0, accuracy: 0.001)
        XCTAssertEqual(ListColor.white.luminance, 1, accuracy: 0.001)
    }

    /// Only the strip along the top is measured: a photo dark on top and white below is dark there.
    func testMeasuresOnlyThePhotosTopStrip() throws {
        let photo = twoBandImage(top: .black, bottom: .white, size: CGSize(width: 400, height: 400))
        let luminance = try XCTUnwrap(StatusBarColor.luminance(ofTop: 50, of: photo, filling: CGSize(width: 400, height: 400)))
        XCTAssertLessThan(luminance, 0.05)
        XCTAssertEqual(StatusBarColor.over(luminance: luminance), .white)
    }

    /// A portrait photo cropped to fill a wide frame loses its top and bottom, as `scaledToFill()`
    /// crops it: the strip measured is the one that shows, not the photo's own top.
    func testMeasuresTheStripThatShowsOnceCroppedToFill() throws {
        // Its top fifth is black, the rest white; a 400×340 frame shows only its middle.
        let photo = twoBandImage(top: .black, bottom: .white, size: CGSize(width: 400, height: 1000), topFraction: 0.2)
        let luminance = try XCTUnwrap(StatusBarColor.luminance(ofTop: 50, of: photo, filling: CGSize(width: 400, height: 340)))
        XCTAssertGreaterThan(luminance, 0.95)
        XCTAssertEqual(StatusBarColor.over(luminance: luminance), .black)
    }

    func testNothingToMeasureInAnEmptyFrame() {
        let photo = twoBandImage(top: .black, bottom: .white, size: CGSize(width: 10, height: 10))
        XCTAssertNil(StatusBarColor.luminance(ofTop: 50, of: photo, filling: .zero))
    }

    private func twoBandImage(top: UIColor, bottom: UIColor, size: CGSize, topFraction: CGFloat = 0.5) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            bottom.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            top.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height * topFraction))
        }
    }
}
