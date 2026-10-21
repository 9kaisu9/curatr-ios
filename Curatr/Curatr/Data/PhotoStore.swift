import Foundation

/// The boundary between a Photo's bytes and wherever they live. Two conformances:
/// `SupabasePhotoStore` against the private `photo` Storage bucket, and `FakePhotoStore` for tests
/// and the Simulator builds that have no backend.
///
/// Bytes only — which Photos an Entry holds travels with the Entry, through `EntryRepository`. And
/// no delete: removing a Photo is an Entry edit, and the backend deletes the bytes itself when the
/// row goes (ADR-0006), so a dropped connection can't leave them behind.
protocol PhotoStore: Sendable {
    /// Stores one of a Photo's copies (`PhotoRendition`) under its id, replacing whatever an
    /// earlier, interrupted attempt left. Only possible once the Entry holding the Photo has been
    /// saved; throws `PhotoStoreError.refused` when the backend won't ever take these bytes.
    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws

    /// A URL to fetch each Photo's `rendition` by, valid for fifteen minutes, for whichever of
    /// `photoIDs` this Account can currently see and has that copy uploaded. The rest are simply
    /// absent.
    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL]
}

extension PhotoStore {
    /// The Photo's full bytes.
    func upload(_ jpeg: Data, for photoID: PhotoID) async throws {
        try await upload(jpeg, for: photoID, as: .full)
    }

    /// URLs to the Photos' full bytes.
    func signedURLs(for photoIDs: [PhotoID]) async throws -> [PhotoID: URL] {
        try await signedURLs(for: photoIDs, as: .full)
    }
}
