import Foundation

/// A fake `PhotoStore`: no network, no backend. Keeps uploaded bytes in memory and signs them as
/// local file URLs, so Photos show in the Simulator as they would against the real store. A test
/// can make chosen Photos' uploads fail, to drive the retry path.
actor FakePhotoStore: PhotoStore {
    private(set) var uploadedJPEGs: [PhotoID: Data] = [:]
    private var failingPhotoIDs: Set<PhotoID> = []
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("FakePhotoStore-\(UUID().uuidString)", isDirectory: true)

    /// Makes every later `upload` of these Photos throw, until called again without them.
    func failUploads(of photoIDs: Set<PhotoID>) {
        failingPhotoIDs = photoIDs
    }

    func upload(_ jpeg: Data, for photoID: PhotoID) async throws {
        if failingPhotoIDs.contains(photoID) {
            throw URLError(.networkConnectionLost)
        }
        uploadedJPEGs[photoID] = jpeg
    }

    func signedURLs(for photoIDs: [PhotoID]) async throws -> [PhotoID: URL] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var urls: [PhotoID: URL] = [:]
        for photoID in photoIDs {
            guard let jpeg = uploadedJPEGs[photoID] else { continue }
            let url = directory.appendingPathComponent("\(photoID.objectName).jpg")
            try jpeg.write(to: url)
            urls[photoID] = url
        }
        return urls
    }
}
