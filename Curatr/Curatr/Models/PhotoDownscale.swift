import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// What every Photo becomes before it leaves the phone (#86, CONTEXT.md Photo): one reduced JPEG,
/// at most `maxLongEdge` pixels on its long edge, at quality `jpegQuality`. The original — often a
/// 12-megapixel HEIC — is never uploaded, stored or served; this is the only version that exists.
///
/// Done with ImageIO rather than by drawing a `UIImage`: it decodes straight to the reduced size
/// without holding the full-resolution bitmap in memory, applies the EXIF orientation as it goes,
/// and writes a fresh JPEG carrying none of the original's metadata — so where a photo was taken
/// never leaves the phone either.
enum PhotoDownscale {
    static let maxLongEdge = 1600
    /// A thumbnail's long edge: three pixels a point for the largest tile a Photo shows in (96pt),
    /// with room to spare.
    static let thumbnailMaxLongEdge = 400
    static let jpegQuality = 0.7

    /// `imageData` in any format ImageIO reads (HEIC, JPEG, PNG, …), downscaled; `nil` if it isn't
    /// an image at all.
    static func jpeg(from imageData: Data) -> Data? {
        jpeg(from: imageData, maxLongEdge: maxLongEdge)
    }

    /// The thumbnail stored beside a Photo, made from `photoJPEG` as `jpeg(from:)` produced it.
    static func thumbnailJPEG(from photoJPEG: Data) -> Data? {
        jpeg(from: photoJPEG, maxLongEdge: thumbnailMaxLongEdge)
    }

    private static func jpeg(from imageData: Data, maxLongEdge: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxLongEdge,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: jpegQuality]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// A camera capture, downscaled. Encoded losslessly-enough first so it takes the same path as a
    /// library pick, orientation included, rather than a second resizing implementation.
    static func jpeg(from image: UIImage) -> Data? {
        image.jpegData(compressionQuality: 1).flatMap(jpeg(from:))
    }
}
