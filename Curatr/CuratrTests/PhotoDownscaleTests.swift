import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Curatr

/// The on-device transform every Photo goes through before upload (#86): whatever the camera or
/// library hands over, what leaves the phone is a JPEG at most 1600px on its long edge.
final class PhotoDownscaleTests: XCTestCase {
    func testALargeHEICBecomesAJPEGWhoseLongEdgeIs1600() throws {
        let original = try encodedImage(width: 4032, height: 3024, type: .heic)

        let downscaled = try XCTUnwrap(PhotoDownscale.jpeg(from: original))

        XCTAssertEqual(try type(of: downscaled), UTType.jpeg.identifier)
        XCTAssertEqual(try pixelSize(of: downscaled), CGSize(width: 1600, height: 1200))
    }

    func testAPortraitPhotoIsBoundByItsHeight() throws {
        let original = try encodedImage(width: 3000, height: 4000, type: .jpeg)

        let downscaled = try XCTUnwrap(PhotoDownscale.jpeg(from: original))

        XCTAssertEqual(try pixelSize(of: downscaled), CGSize(width: 1200, height: 1600))
    }

    func testASmallPhotoIsNeverScaledUp() throws {
        let original = try encodedImage(width: 800, height: 600, type: .png)

        let downscaled = try XCTUnwrap(PhotoDownscale.jpeg(from: original))

        XCTAssertEqual(try type(of: downscaled), UTType.jpeg.identifier)
        XCTAssertEqual(try pixelSize(of: downscaled), CGSize(width: 800, height: 600))
    }

    func testWhereAPhotoWasTakenDoesNotLeaveThePhone() throws {
        let original = try encodedImage(
            width: 2000, height: 1500, type: .jpeg,
            properties: [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 51.5, kCGImagePropertyGPSLongitude: 0.1]]
        )
        XCTAssertNotNil(try properties(of: original)[kCGImagePropertyGPSDictionary as String])

        let downscaled = try XCTUnwrap(PhotoDownscale.jpeg(from: original))

        XCTAssertNil(try properties(of: downscaled)[kCGImagePropertyGPSDictionary as String])
    }

    func testACameraImageIsDownscaledTheSameWay() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800), format: scaleOneFormat).image { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }

        let downscaled = try XCTUnwrap(PhotoDownscale.jpeg(from: image))

        XCTAssertEqual(try type(of: downscaled), UTType.jpeg.identifier)
        XCTAssertEqual(try pixelSize(of: downscaled), CGSize(width: 1600, height: 1200))
    }

    /// A thumbnail is made from the Photo as it leaves the phone, for the tiles every Photo shows in:
    /// at most 400px, a few tens of KB, against the Photo's few hundred.
    func testAPhotosThumbnailIsAJPEGWhoseLongEdgeIs400() throws {
        let photo = try XCTUnwrap(PhotoDownscale.jpeg(from: encodedImage(width: 4032, height: 3024, type: .heic)))

        let thumbnail = try XCTUnwrap(PhotoDownscale.thumbnailJPEG(from: photo))

        XCTAssertEqual(try type(of: thumbnail), UTType.jpeg.identifier)
        XCTAssertEqual(try pixelSize(of: thumbnail), CGSize(width: 400, height: 300))
        XCTAssertLessThan(thumbnail.count, photo.count)
    }

    func testASmallPhotosThumbnailIsNeverScaledUp() throws {
        let photo = try XCTUnwrap(PhotoDownscale.jpeg(from: encodedImage(width: 300, height: 200, type: .jpeg)))

        let thumbnail = try XCTUnwrap(PhotoDownscale.thumbnailJPEG(from: photo))

        XCTAssertEqual(try pixelSize(of: thumbnail), CGSize(width: 300, height: 200))
    }

    func testDataThatIsNotAnImageProducesNothing() {
        XCTAssertNil(PhotoDownscale.jpeg(from: Data("not an image".utf8)))
    }

    // MARK: Helpers

    private var scaleOneFormat: UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return format
    }

    private func encodedImage(
        width: Int, height: Int, type: UTType, properties: [CFString: Any] = [:]
    ) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: scaleOneFormat).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func source(of data: Data) throws -> CGImageSource {
        try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    }

    private func type(of data: Data) throws -> String? {
        CGImageSourceGetType(try source(of: data)) as String?
    }

    private func properties(of data: Data) throws -> [String: Any] {
        (CGImageSourceCopyPropertiesAtIndex(try source(of: data), 0, nil) as? [String: Any]) ?? [:]
    }

    private func pixelSize(of data: Data) throws -> CGSize {
        let properties = try properties(of: data)
        return CGSize(
            width: try XCTUnwrap(properties[kCGImagePropertyPixelWidth as String] as? Int),
            height: try XCTUnwrap(properties[kCGImagePropertyPixelHeight as String] as? Int)
        )
    }
}
