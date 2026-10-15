import Foundation
import Supabase

/// The real `SharingRepository`: named grants, grant-links and Watch against Postgres (#88).
///
/// Nearly everything is an RPC (see the `sharing_grants_and_watch` migration), since a grant comes
/// into being only by claiming a link and the owner's membership list reads other Accounts'
/// identities, neither of which a client may do on a table directly. The two plain table reads are
/// the owner's own Share Link and a watcher dismissing their own Watch, both scoped by RLS.
///
/// Constructed from an `AccountSession`, as the other Supabase repositories are, or from none at
/// all. Signed out, it sends only the anon key, which is all `open` needs: opening a link leaves
/// no record and requires no Account (ADR-0004). Every other call needs a session and fails without
/// one.
actor SupabaseSharingRepository: SharingRepository {
    private let client: SupabaseClient
    private let accountSession: AccountSession?

    init(accountSession: AccountSession?) {
        self.accountSession = accountSession
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            // nil leaves the client's default `Bearer <anon key>` in place. Without this option the
            // client would read whatever session the app last stored for this URL instead.
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession?.accessToken() }))
        )
    }

    func createGrantLink(for listID: ListID, permission: Permission) async throws -> SharingLink {
        do {
            let token: String = try await client
                .rpc("create_grant_link", params: CreateGrantLinkParams(listID: listID.rawValue, permission: permission.rawValue))
                .execute()
                .value
            return .grant(token: token)
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    /// RLS shows only the caller's own Lists' Share Links, so another Account's List reads as
    /// having none rather than failing.
    func loadShareLink(for listID: ListID) async throws -> SharingLink? {
        do {
            let rows: [ShareLinkRow] = try await client
                .from("share_link")
                .select("token")
                .eq("list_id", value: listID.rawValue)
                .execute()
                .value
            return rows.first.map { .shareLink(token: $0.token) }
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func loadMembership(for listID: ListID) async throws -> Membership {
        do {
            let loaded: LoadedMembership = try await client
                .rpc("load_membership", params: ListIDParam(listID: listID.rawValue))
                .execute()
                .value
            return loaded.membership
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func revokeGrant(on listID: ListID, from accountID: AccountID) async throws {
        do {
            try await client
                .rpc("revoke_grant", params: RevokeGrantParams(listID: listID.rawValue, accountID: accountID.rawValue))
                .execute()
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func open(_ link: SharingLink) async throws -> SharedListPreview {
        let function = switch link {
        case .grant: "open_grant_link"
        case .shareLink: "open_share_link"
        }
        do {
            let loaded: LoadedSharedListPreview = try await client
                .rpc(function, params: TokenParam(link: link))
                .execute()
                .value
            return loaded.preview
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    /// One per preview, remembering each URL for 10 of its 15 minutes, so none expires under a
    /// picture still loading.
    nonisolated func photoStore(for link: SharingLink) -> PhotoStore {
        CachingPhotoStore(
            base: LinkPhotoStore(link: link, accountSession: accountSession),
            reuseFor: TimeInterval(LinkPhotoStore.signedURLLifetime - 5 * 60)
        )
    }

    func watch(_ link: SharingLink) async throws -> ListID {
        let function = switch link {
        case .grant: "claim_grant_link"
        case .shareLink: "watch_share_link"
        }
        do {
            let listID: UUID = try await client
                .rpc(function, params: TokenParam(link: link))
                .execute()
                .value
            return ListID(rawValue: listID)
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func loadWatchedLists() async throws -> [WatchedList] {
        do {
            let loaded: [LoadedWatchedList] = try await client
                .rpc("load_watched_lists")
                .execute()
                .value
            return loaded.map(\.watchedList)
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func leave(_ listID: ListID) async throws {
        do {
            try await client
                .rpc("leave_list", params: ListIDParam(listID: listID.rawValue))
                .execute()
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    /// RLS lets a watcher delete only their own Watches, so this can't reach anyone else's.
    func dismissWatch(of listID: ListID) async throws {
        do {
            try await client
                .from("watch")
                .delete()
                .eq("list_id", value: listID.rawValue)
                .execute()
        } catch {
            throw SharingRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }
}

// MARK: - Parameters

/// Encoded under their Postgres argument names — `PostgrestClient` uses each property's own key,
/// so these `CodingKeys` are load-bearing (see `SaveEntryParams`).
struct CreateGrantLinkParams: Encodable, Sendable {
    let listID: UUID
    let permission: String

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case permission = "p_permission"
    }
}

struct ListIDParam: Encodable, Sendable {
    let listID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
    }
}

struct RevokeGrantParams: Encodable, Sendable {
    let listID: UUID
    let accountID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case accountID = "p_account_id"
    }
}

struct TokenParam: Encodable, Sendable {
    let token: String

    init(link: SharingLink) {
        token = link.token
    }

    enum CodingKeys: String, CodingKey {
        case token = "p_token"
    }
}

// MARK: - Read rows

private struct ShareLinkRow: Decodable, Sendable {
    let token: String
}

/// What `open_grant_link`/`open_share_link` return. `details`, `schema` and `entries` are shaped
/// exactly as a `list` row, `load_schema` and `load_entries` are, so they read through the same
/// decoders.
struct LoadedSharedListPreview: Decodable, Sendable {
    let listID: UUID
    let permission: Permission
    let details: ListDetailsRow
    let schema: LoadedSchema
    let entries: [LoadedEntry]
    let owner: ProfileSummaryRow?

    enum CodingKeys: String, CodingKey {
        case listID = "list_id"
        case permission
        case details
        case schema
        case entries
        case owner
    }

    var preview: SharedListPreview {
        SharedListPreview(
            listID: ListID(rawValue: listID),
            permission: permission,
            details: details.listDetails,
            schema: schema.schemaDraft,
            entries: entries.map(\.entry),
            owner: owner?.summary
        )
    }
}

/// One row of `load_watched_lists`: `details`, `permission`, `owner` and `invited` are all there
/// while the List can still be read, and all null once it's a dead tile.
struct LoadedWatchedList: Decodable, Sendable {
    let listID: UUID
    let listName: String
    let details: ListDetailsRow?
    let permission: Permission?
    let owner: ProfileSummaryRow?
    let invited: Bool?

    enum CodingKeys: String, CodingKey {
        case listID = "list_id"
        case listName = "list_name"
        case details
        case permission
        case owner
        case invited
    }

    var watchedList: WatchedList {
        let id = ListID(rawValue: listID)
        guard let details, let permission else {
            return .unavailable(listID: id, name: listName)
        }
        return .available(ListSummary(
            id: id, details: details.listDetails, access: .watching(permission, invited: invited ?? false), owner: owner?.summary
        ))
    }
}

struct LoadedMembership: Decodable, Sendable {
    let grants: [LoadedGrant]
    let watchers: [LoadedWatcher]

    struct LoadedGrant: Decodable, Sendable {
        let accountID: UUID
        let name: String
        let permission: Permission

        enum CodingKeys: String, CodingKey {
            case accountID = "account_id"
            case name
            case permission
        }
    }

    struct LoadedWatcher: Decodable, Sendable {
        let accountID: UUID
        let name: String

        enum CodingKeys: String, CodingKey {
            case accountID = "account_id"
            case name
        }
    }

    var membership: Membership {
        Membership(
            grants: grants.map { .init(accountID: AccountID(rawValue: $0.accountID), name: $0.name, permission: $0.permission) },
            watchers: watchers.map { .init(accountID: AccountID(rawValue: $0.accountID), name: $0.name) }
        )
    }
}

/// Spelled as Postgres's `permission` enum spells it.
extension Permission: Decodable {}
