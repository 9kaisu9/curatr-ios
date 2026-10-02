import Foundation

/// The boundary between a Photo's bytes and wherever they live. Two conformances:
/// `SupabasePhotoStore` against the private `photo` Storage bucket, and `FakePhotoStore` for tests
/// and the Simulator builds that have no backend.
///
/// Bytes only — which Photos an Entry holds travels with the Entry, through `EntryRepository`. And
/// no delete: removing a Photo is an Entry edit, and the backend deletes the bytes itself when the
/// row goes (ADR-0006), so a dropped connection can't leave them behind.
protocol PhotoStore: Sendable {
    /// Stores a Photo's downscaled JPEG under its id, replacing whatever an earlier, interrupted
    /// attempt left. Only possible once the Entry holding the Photo has been saved.
    func upload(_ jpeg: Data, for photoID: PhotoID) async throws

    /// A URL to fetch each Photo by, valid for about an hour, for whichever of `photoIDs` this
    /// Account can currently see and has bytes uploaded. The rest are simply absent.
    func signedURLs(for photoIDs: [PhotoID]) async throws -> [PhotoID: URL]
}
