import Foundation

/// A fake `PhotoStore`: no network, no backend. Keeps uploaded bytes in memory and signs them as
/// local file URLs, so Photos show in the Simulator as they would against the real store. A test
/// can make chosen Photos' uploads fail, to drive the retry path, or be refused outright.
actor FakePhotoStore: PhotoStore {
    private(set) var uploadedJPEGs: [PhotoID: Data] = [:]
    private(set) var uploadedThumbnails: [PhotoID: Data] = [:]
    private var failingPhotoIDs: Set<PhotoID> = []
    private var failingThumbnailPhotoIDs: Set<PhotoID> = []
    private var refusedPhotoIDs: Set<PhotoID> = []
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("FakePhotoStore-\(UUID().uuidString)", isDirectory: true)

    /// Makes every later `upload` of these Photos throw, until called again without them.
    func failUploads(of photoIDs: Set<PhotoID>) {
        failingPhotoIDs = photoIDs
    }

    /// Makes every later `upload` of these Photos throw `PhotoStoreError.refused`, as the backend does
    /// for a Photo no saved Entry holds.
    func refuseUploads(of photoIDs: Set<PhotoID>) {
        refusedPhotoIDs = photoIDs
    }

    /// Makes every later thumbnail `upload` of these Photos throw, leaving their full bytes alone.
    func failThumbnailUploads(of photoIDs: Set<PhotoID>) {
        failingThumbnailPhotoIDs = photoIDs
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        if refusedPhotoIDs.contains(photoID) {
            throw PhotoStoreError.refused
        }
        switch rendition {
        case .full:
            if failingPhotoIDs.contains(photoID) {
                throw URLError(.networkConnectionLost)
            }
            uploadedJPEGs[photoID] = jpeg
        case .thumbnail:
            if failingThumbnailPhotoIDs.contains(photoID) {
                throw URLError(.networkConnectionLost)
            }
            uploadedThumbnails[photoID] = jpeg
        }
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stored = rendition == .full ? uploadedJPEGs : uploadedThumbnails
        var urls: [PhotoID: URL] = [:]
        for photoID in photoIDs {
            guard let jpeg = stored[photoID] else { continue }
            let url = directory.appendingPathComponent("\(rendition.objectName(for: photoID)).jpg")
            try jpeg.write(to: url)
            urls[photoID] = url
        }
        return urls
    }
}

#if DEBUG
import UIKit

extension FakePhotoStore {
    /// Stores a drawn picture, warm gradient over a lighter corner, as both renditions of `photoID`:
    /// a fixture Entry's Main Photo, with no picker needed to put one there.
    func seedFixturePhoto(_ photoID: PhotoID) {
        let size = CGSize(width: 1200, height: 800)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(red: 0.85, green: 0.6, blue: 0.35, alpha: 1), UIColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 1)]
            let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: [0, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            UIColor.white.withAlphaComponent(0.25).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 120, y: 120, width: 420, height: 420))
        }
        guard let jpeg = image.jpegData(compressionQuality: 0.8) else { return }
        uploadedJPEGs[photoID] = jpeg
        uploadedThumbnails[photoID] = jpeg
    }
}
#endif
