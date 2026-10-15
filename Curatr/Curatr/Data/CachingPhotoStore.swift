import Foundation

/// A `PhotoStore` that remembers each Photo's signed URL while it's still good, in front of the one
/// that signs them. Without it every appearance of a Photo — each tile, each return to a screen —
/// paid a signing round trip, and got a URL with a fresh token, so the bytes it named were never in
/// any cache either: every view of a Photo downloaded it again.
///
/// Photos with no good URL are signed together, in one request. A Photo the store couldn't sign
/// isn't remembered as unsignable — its upload may land a moment later — and uploading a Photo's
/// bytes forgets its URL, so what was fetched before isn't shown in place of what replaced it.
actor CachingPhotoStore: PhotoStore {
    private let base: PhotoStore
    private let reuseFor: TimeInterval
    private let now: @Sendable () -> Date
    private var signed: [Key: (url: URL, at: Date)] = [:]

    private struct Key: Hashable {
        let photoID: PhotoID
        let rendition: PhotoRendition
    }

    /// `reuseFor` should fall short of the URLs' lifetime, so one handed out is never about to
    /// expire under the image it's still loading.
    init(base: PhotoStore, reuseFor: TimeInterval, now: @escaping @Sendable () -> Date = Date.init) {
        self.base = base
        self.reuseFor = reuseFor
        self.now = now
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        signed[Key(photoID: photoID, rendition: rendition)] = nil
        try await base.upload(jpeg, for: photoID, as: rendition)
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        var urls: [PhotoID: URL] = [:]
        var unsigned: [PhotoID] = []
        for photoID in photoIDs {
            if let entry = signed[Key(photoID: photoID, rendition: rendition)], now().timeIntervalSince(entry.at) < reuseFor {
                urls[photoID] = entry.url
            } else {
                unsigned.append(photoID)
            }
        }
        guard !unsigned.isEmpty else { return urls }
        let signedAt = now()
        for (photoID, url) in try await base.signedURLs(for: unsigned, as: rendition) {
            signed[Key(photoID: photoID, rendition: rendition)] = (url, signedAt)
            urls[photoID] = url
        }
        return urls
    }
}
