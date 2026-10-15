import Foundation

/// A fake `PhotoStore`: no network, no backend. Keeps uploaded bytes in memory and signs them as
/// local file URLs, so Photos show in the Simulator as they would against the real store. A test
/// can make chosen Photos' uploads fail, to drive the retry path.
actor FakePhotoStore: PhotoStore {
    private(set) var uploadedJPEGs: [PhotoID: Data] = [:]
    private(set) var uploadedThumbnails: [PhotoID: Data] = [:]
    private var failingPhotoIDs: Set<PhotoID> = []
    private var failingThumbnailPhotoIDs: Set<PhotoID> = []
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("FakePhotoStore-\(UUID().uuidString)", isDirectory: true)

    /// Makes every later `upload` of these Photos throw, until called again without them.
    func failUploads(of photoIDs: Set<PhotoID>) {
        failingPhotoIDs = photoIDs
    }

    /// Makes every later thumbnail `upload` of these Photos throw, leaving their full bytes alone.
    func failThumbnailUploads(of photoIDs: Set<PhotoID>) {
        failingThumbnailPhotoIDs = photoIDs
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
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
