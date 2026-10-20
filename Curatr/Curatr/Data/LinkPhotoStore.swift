import Foundation
import Supabase

/// Where a link's preview fetches its Photos from (#107). `SupabasePhotoStore` can't serve it:
/// Storage signs a Photo only for an Account that can already see its List, and seeing it is what
/// the person previewing hasn't done yet — or, signed out, there's no Account at all. So this asks
/// `sign-photo-urls` to sign them on the strength of the link itself, for as long as the link opens
/// the List: a grant-link until it's claimed or expires, a Share Link until it's regenerated.
///
/// Signed in, it sends the Account's access token, so a grant-link the Account claimed still signs.
/// The URLs last fifteen minutes, as the Share Link page's do. Read-only: a preview never uploads.
actor LinkPhotoStore: PhotoStore {
    /// `sign-photo-urls`' lifetime for what it signs (`SIGNED_URL_TTL_SECONDS`).
    static let signedURLLifetime = 15 * 60

    /// How long `CachingPhotoStore` hands out one of these URLs again: 10 of its 15 minutes, so
    /// none expires under a picture still loading.
    static let signedURLReuse = TimeInterval(signedURLLifetime - 5 * 60)

    private let link: SharingLink
    private let client: SupabaseClient

    init(link: SharingLink, accountSession: AccountSession?) {
        self.link = link
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            // nil leaves the client's default `Bearer <anon key>` in place, as
            // `SupabaseSharingRepository` does signed out.
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession?.accessToken() }))
        )
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        throw LinkPhotoStoreError.readOnly
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        guard !photoIDs.isEmpty else { return [:] }
        let response: SignPhotoURLsResponse = try await client.functions.invoke(
            "sign-photo-urls",
            options: FunctionInvokeOptions(body: SignPhotoURLsRequestBody(link: link, photoIDs: photoIDs, rendition: rendition))
        )
        return response.urls(for: photoIDs, servedFrom: SupabaseConfig.url)
    }
}

enum LinkPhotoStoreError: Error {
    /// A link's preview shows a List; nothing in it is ever written.
    case readOnly
}

// MARK: - Request/response

/// `sign-photo-urls`' request body, matching `supabase/functions/sign-photo-urls/handler.ts`'s
/// contract: a Share Link's token under `token`, a grant-link's under `grant_link_token`.
struct SignPhotoURLsRequestBody: Encodable, Sendable {
    let token: String?
    let grantLinkToken: String?
    let photoIDs: [String]
    let rendition: String

    init(link: SharingLink, photoIDs: [PhotoID], rendition: PhotoRendition) {
        switch link {
        case let .shareLink(token):
            self.token = token
            grantLinkToken = nil
        case let .grant(token):
            self.token = nil
            grantLinkToken = token
        }
        self.photoIDs = photoIDs.map(\.objectName)
        self.rendition = rendition.wireName
    }

    enum CodingKeys: String, CodingKey {
        case token
        case grantLinkToken = "grant_link_token"
        case photoIDs = "photo_ids"
        case rendition
    }
}

/// `sign-photo-urls`' answer: `{"urls": {"<photo id>": "<signed url>"}}`, leaving out any Photo it
/// won't sign.
struct SignPhotoURLsResponse: Decodable, Sendable {
    let urls: [String: URL]

    /// Each of `photoIDs`' URL, served from `projectURL`. The function signs against the project URL
    /// it sees, which locally is the stack's internal one (`http://kong:8000`) that no device can
    /// reach; each URL's path and token are the signature, so they're kept and the host swapped —
    /// as the Worker does for the Share Link page.
    func urls(for photoIDs: [PhotoID], servedFrom projectURL: URL) -> [PhotoID: URL] {
        var result: [PhotoID: URL] = [:]
        for photoID in photoIDs {
            guard let signed = urls[photoID.objectName],
                  let components = URLComponents(url: signed, resolvingAgainstBaseURL: false),
                  var served = URLComponents(url: projectURL, resolvingAgainstBaseURL: false)
            else { continue }
            served.path = served.path.trimmingSuffix("/") + components.path
            served.percentEncodedQuery = components.percentEncodedQuery
            if let url = served.url {
                result[photoID] = url
            }
        }
        return result
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
