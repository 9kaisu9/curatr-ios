import Foundation
import Supabase

/// The real `PhotoStore`: the private `photo` Storage bucket, each Photo's bytes under its id. Every
/// request runs as the signed-in Account, so Storage's policies decide what it may do — upload only
/// for a live Photo in a List it can edit, sign only for one in a List it can see — and losing a
/// List loses its Photos with it, since there is nothing else to revoke. Constructed from an
/// `AccountSession`, like `SupabaseEntryRepository`.
actor SupabasePhotoStore: PhotoStore {
    /// Fifteen minutes, the same as the Share Link page's (`LinkPhotoStore`), per #101. Losing a
    /// List stops new URLs at once, but one already minted keeps serving its bytes until it
    /// expires — so this is how long a Photo can outlive losing access, and it's kept short.
    static let signedURLLifetime = 15 * 60

    /// How long `CachingPhotoStore` hands out one of these URLs again: 10 of its 15 minutes, so
    /// none expires under a picture still loading.
    static let signedURLReuse = TimeInterval(signedURLLifetime - 5 * 60)

    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        do {
            try await client.storage.from("photo").upload(
                rendition.objectName(for: photoID),
                data: jpeg,
                options: FileOptions(contentType: "image/jpeg", upsert: true)
            )
        } catch let error as StorageError where Self.isRefusal(error) {
            throw PhotoStoreError.refused
        }
    }

    /// Storage's policies (`can_write_photo`) turning the object down, which it reports as a 403
    /// row-level security violation. Matched narrowly, so an expired token or an outage is never
    /// mistaken for it: a refused Photo is let go for good (#104).
    private static func isRefusal(_ error: StorageError) -> Bool {
        error.statusCode == "403" && error.message.localizedCaseInsensitiveContains("row-level security")
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        guard !photoIDs.isEmpty else { return [:] }
        let photoIDsByName = Dictionary(
            photoIDs.map { (rendition.objectName(for: $0), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let results = try await client.storage.from("photo").createSignedURLs(
            paths: Array(photoIDsByName.keys),
            expiresIn: Self.signedURLLifetime
        )
        var urls: [PhotoID: URL] = [:]
        for result in results {
            if case let .success(path, signedURL) = result, let photoID = photoIDsByName[path] {
                urls[photoID] = signedURL
            }
        }
        return urls
    }
}
