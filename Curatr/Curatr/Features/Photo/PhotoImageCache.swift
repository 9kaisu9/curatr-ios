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
    /// Full-size pictures, fetched only for `PhotoViewer` and `HeroPhoto`, kept apart so they never
    /// stand in for a tile's thumbnail or push the tiles out.
    private let fullImages = NSCache<NSUUID, UIImage>()
    private let fetch: @Sendable (URL) async throws -> Data

    init(fetch: @escaping @Sendable (URL) async throws -> Data = { try await URLSession.shared.data(from: $0).0 }) {
        self.fetch = fetch
        // Decoded pictures are large (a 1600px Photo is ~8MB); this keeps a screenful or two.
        images.totalCostLimit = 150 * 1024 * 1024
        fullImages.totalCostLimit = 60 * 1024 * 1024
    }

    /// The Photo's picture if it's already here — for showing it without a placeholder flash.
    func cachedImage(for photoID: PhotoID) -> UIImage? {
        images.object(forKey: photoID.rawValue as NSUUID)
    }

    /// The Photo's picture, from here or else fetched through `store` and kept — or why there's
    /// none: its bytes are known not to be in `store` (see `PhotoStore.signedURLs`), or only
    /// couldn't be had this time, and are tried again next time.
    ///
    /// Fetched from the Photo's thumbnail: every place a Photo shows is a tile, bar `PhotoViewer`
    /// and `HeroPhoto`, which ask `fullImage(for:in:)` for more. One with no thumbnail — stored
    /// before thumbnails, or whose thumbnail upload failed — falls back to its full bytes.
    func lookUp(_ photoID: PhotoID, in store: PhotoStore) async -> PhotoLookup {
        if let cached = cachedImage(for: photoID) { return .image(cached) }
        let url: URL
        do {
            guard let signed = try await signedURL(for: photoID, from: store) else { return .notStored }
            url = signed
        } catch {
            return .unavailable
        }
        guard let data = try? await fetch(url), let image = UIImage(data: data) else { return .unavailable }
        // Decoded here, off the main thread, rather than on first draw while scrolling.
        let prepared = await image.byPreparingForDisplay() ?? image
        images.setObject(prepared, forKey: photoID.rawValue as NSUUID, cost: prepared.decodedByteCount)
        return .image(prepared)
    }

    /// The Photo's full picture if it's already here — for showing it without the thumbnail first.
    func cachedFullImage(for photoID: PhotoID) -> UIImage? {
        fullImages.object(forKey: photoID.rawValue as NSUUID)
    }

    /// The Photo's full bytes as a picture, for `PhotoViewer` and `HeroPhoto` — from here, or fetched
    /// and kept. `nil` when there are none to have, or not this time; they keep the thumbnail then.
    func fullImage(for photoID: PhotoID, in store: PhotoStore) async -> UIImage? {
        if let cached = cachedFullImage(for: photoID) { return cached }
        guard let url = try? await store.signedURLs(for: [photoID], as: .full)[photoID],
              let data = try? await fetch(url),
              let image = UIImage(data: data)
        else { return nil }
        let prepared = await image.byPreparingForDisplay() ?? image
        fullImages.setObject(prepared, forKey: photoID.rawValue as NSUUID, cost: prepared.decodedByteCount)
        return prepared
    }
}

/// What `PhotoImageCache.lookUp` found for a Photo.
enum PhotoLookup: Equatable {
    case image(UIImage)
    /// The store answered and signed neither copy: to an Account that can see the Photo's List, its
    /// bytes never reached Storage (#149). To one that can't, it looks the same — the store won't
    /// say which.
    case notStored
    /// Signing or fetching failed — offline, say — so nothing is known about the bytes.
    case unavailable

    var image: UIImage? {
        if case let .image(image) = self { image } else { nil }
    }
}

/// The Photo's thumbnail URL, else its full bytes'; `nil` only when the store answered for both and
/// signed neither. A thumbnail the store couldn't be asked about still falls back to the full bytes.
private func signedURL(for photoID: PhotoID, from store: PhotoStore) async throws -> URL? {
    let thumbnail: Result<URL?, Error>
    do {
        thumbnail = .success(try await store.signedURLs(for: [photoID], as: .thumbnail)[photoID])
    } catch {
        thumbnail = .failure(error)
    }
    if case let .success(url?) = thumbnail { return url }
    let full = try await store.signedURLs(for: [photoID], as: .full)[photoID]
    if full == nil, case let .failure(error) = thumbnail { throw error }
    return full
}

private extension UIImage {
    var decodedByteCount: Int {
        guard let cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
