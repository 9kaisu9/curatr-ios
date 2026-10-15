import Foundation
import Supabase

/// The real `PhotoStore`: the private `photo` Storage bucket, each Photo's bytes under its id. Every
/// request runs as the signed-in Account, so Storage's policies decide what it may do — upload only
/// for a live Photo in a List it can edit, sign only for one in a List it can see — and losing a
/// List loses its Photos with it, since there is nothing else to revoke. Constructed from an
/// `AccountSession`, like `SupabaseEntryRepository`.
actor SupabasePhotoStore: PhotoStore {
    /// About an hour, per #86. Minted under the Account's own access, so a shorter life buys
    /// nothing: a URL is only ever given to someone who could mint another.
    static let signedURLLifetime = 60 * 60

    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        try await client.storage.from("photo").upload(
            rendition.objectName(for: photoID),
            data: jpeg,
            options: FileOptions(contentType: "image/jpeg", upsert: true)
        )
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
