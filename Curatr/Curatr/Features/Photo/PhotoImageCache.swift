import UIKit

/// Photos' pictures already fetched and decoded, kept in memory by Photo, so a Photo shown once
/// shows again at once — scrolling back, or returning to a screen — instead of waiting on the
/// network a second time. One per signed-in session (`SignedInRootView`), so nothing one Account
/// fetched is ever shown to the next; the system evicts from it under memory pressure.
///
/// Keyed by Photo rather than by URL: a Photo's bytes never change once uploaded — a new picture is
/// a new Photo — and a signed URL does change, each time it's re-signed.
final class PhotoImageCache: @unchecked Sendable {
    private let images = NSCache<NSUUID, UIImage>()
    private let fetch: @Sendable (URL) async throws -> Data

    init(fetch: @escaping @Sendable (URL) async throws -> Data = { try await URLSession.shared.data(from: $0).0 }) {
        self.fetch = fetch
        // Decoded pictures are large (a 1600px Photo is ~8MB); this keeps a screenful or two.
        images.totalCostLimit = 150 * 1024 * 1024
    }

    /// The Photo's picture if it's already here — for showing it without a placeholder flash.
    func cachedImage(for photoID: PhotoID) -> UIImage? {
        images.object(forKey: photoID.rawValue as NSUUID)
    }

    /// The Photo's picture, from here or else fetched through `store` and kept. `nil` for one with
    /// no URL to show (see `PhotoStore.signedURLs`), or whose fetch failed — tried again next time.
    ///
    /// Fetched from the Photo's thumbnail: every place a Photo shows is a tile. One with no
    /// thumbnail — stored before thumbnails, or whose thumbnail upload failed — falls back to its
    /// full bytes.
    func image(for photoID: PhotoID, from store: PhotoStore) async -> UIImage? {
        if let cached = cachedImage(for: photoID) { return cached }
        guard let url = await signedURL(for: photoID, from: store),
              let data = try? await fetch(url),
              let image = UIImage(data: data)
        else { return nil }
        // Decoded here, off the main thread, rather than on first draw while scrolling.
        let prepared = await image.byPreparingForDisplay() ?? image
        images.setObject(prepared, forKey: photoID.rawValue as NSUUID, cost: prepared.decodedByteCount)
        return prepared
    }
}

private func signedURL(for photoID: PhotoID, from store: PhotoStore) async -> URL? {
    if let thumbnail = try? await store.signedURLs(for: [photoID], as: .thumbnail)[photoID] {
        return thumbnail
    }
    return try? await store.signedURLs(for: [photoID], as: .full)[photoID]
}

private extension UIImage {
    var decodedByteCount: Int {
        guard let cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
