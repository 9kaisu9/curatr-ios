import Foundation
import Supabase

/// The real `ProfileRepository` against Postgres (#91). The Account's own Profile is
/// `load_own_profile`, and its `profile` row is what RLS lets it write — those three columns only;
/// its Handle changes through `set_handle`. Anyone else's is `load_profile`, which shapes what a
/// Profile shows, and only while it's public (#193).
actor SupabaseProfileRepository: ProfileRepository {
    private let client: SupabaseClient
    private let accountID: UUID?

    /// Signed out (nil), only `loadProfile` works, as on the web.
    init(accountSession: AccountSession?) {
        accountID = accountSession?.accountID.rawValue
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            // nil leaves the client's default `Bearer <anon key>` in place, as
            // `SupabaseSharingRepository` explains.
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession?.accessToken() }))
        )
    }

    /// Creates the Profile first if the Account's first sign-in couldn't.
    func loadOwnProfile() async throws -> OwnProfile {
        do {
            return try await loadOwn()
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func saveOwnProfile(_ edit: ProfileEdit) async throws -> OwnProfile {
        do {
            try await client
                .from("profile")
                .update(ProfileEditRow(edit: edit))
                .eq("account_id", value: try signedInAccountID())
                .execute()
            return try await loadOwn()
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func setHandle(_ handle: String) async throws -> OwnProfile {
        do {
            let loaded: LoadedOwnProfile = try await client
                .rpc("set_handle", params: HandleParam(handle: handle))
                .execute()
                .value
            return try loaded.ownProfile()
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func suggestedHandle() async throws -> String? {
        do {
            let suggested: String? = try await client.rpc("suggested_handle").execute().value
            return suggested
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func markHandlePrompted() async throws {
        do {
            try await client.rpc("mark_handle_prompted").execute()
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func loadProfile(handle: String) async throws -> PublicProfile {
        do {
            let loaded: LoadedProfile = try await client
                .rpc("load_profile", params: HandleParam(handle: handle))
                .execute()
                .value
            return loaded.publicProfile
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    private func loadOwn() async throws -> OwnProfile {
        let loaded: LoadedOwnProfile = try await client.rpc("load_own_profile").execute().value
        return try loaded.ownProfile()
    }

    private func signedInAccountID() throws -> UUID {
        guard let accountID else { throw ProfileRepositoryError.loadFailed }
        return accountID
    }
}

// MARK: - Parameters

private struct HandleParam: Encodable, Sendable {
    let handle: String

    enum CodingKeys: String, CodingKey {
        case handle = "p_handle"
    }
}

/// The three columns an Account may write, each sent even when nil — a nil clears it.
private struct ProfileEditRow: Encodable, Sendable {
    let displayName: String?
    let bio: String?
    let picturePhotoID: String?

    init(edit: ProfileEdit) {
        displayName = edit.savedDisplayName
        bio = edit.savedBio
        picturePhotoID = edit.picture?.objectName
    }

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case bio
        case picturePhotoID = "picture_photo_id"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(bio, forKey: .bio)
        try container.encode(picturePhotoID, forKey: .picturePhotoID)
    }
}

// MARK: - Read rows

/// A `profile` row, or `load_profile`'s or `load_own_profile`'s answer minus the rest: the same keys
/// every way.
struct ProfileRow: Decodable, Sendable {
    static let columns = "handle,display_name,bio,picture_photo_id"

    let handle: String
    let displayName: String?
    let bio: String?
    let picturePhotoID: UUID?

    enum CodingKeys: String, CodingKey {
        case handle
        case displayName = "display_name"
        case bio
        case picturePhotoID = "picture_photo_id"
    }

    var profile: Profile {
        Profile(handle: handle, displayName: displayName, bio: bio, picture: picturePhotoID.map { PhotoID(rawValue: $0) })
    }
}

/// What `load_own_profile` and `set_handle` return: the `profile` row's keys, plus what only the
/// Account may know.
struct LoadedOwnProfile: Decodable, Sendable {
    let profile: ProfileRow
    let signedInName: String?
    let isPublic: Bool
    let renamableFrom: String?
    let handlePrompted: Bool

    enum CodingKeys: String, CodingKey {
        case signedInName = "signed_in_name"
        case isPublic = "is_public"
        case renamableFrom = "renamable_from"
        case handlePrompted = "handle_prompted"
    }

    init(from decoder: Decoder) throws {
        profile = try ProfileRow(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        signedInName = try container.decodeIfPresent(String.self, forKey: .signedInName)
        isPublic = try container.decode(Bool.self, forKey: .isPublic)
        renamableFrom = try container.decodeIfPresent(String.self, forKey: .renamableFrom)
        handlePrompted = try container.decode(Bool.self, forKey: .handlePrompted)
    }

    func ownProfile() throws -> OwnProfile {
        var renamable: Date?
        if let renamableFrom {
            guard let date = Self.postgresTimestamp(renamableFrom) else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "bad renamable_from \(renamableFrom)"))
            }
            renamable = date
        }
        return OwnProfile(
            profile: profile.profile,
            signedInName: signedInName,
            isPublic: isPublic,
            renamableFrom: renamable,
            handlePrompted: handlePrompted
        )
    }

    private static func postgresTimestamp(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }
}

/// How `profile_summary` names an Account, wherever a List carries its `owner`.
struct ProfileSummaryRow: Decodable, Sendable, Equatable {
    let handle: String
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case handle
        case displayName = "display_name"
    }

    var summary: ProfileSummary {
        ProfileSummary(handle: handle, displayName: displayName)
    }
}

/// What `load_profile` returns.
struct LoadedProfile: Decodable, Sendable {
    let profile: ProfileRow
    let lists: [LoadedProfileList]

    enum CodingKeys: String, CodingKey {
        case lists
    }

    init(from decoder: Decoder) throws {
        profile = try ProfileRow(from: decoder)
        lists = try decoder.container(keyedBy: CodingKeys.self).decode([LoadedProfileList].self, forKey: .lists)
    }

    var publicProfile: PublicProfile {
        PublicProfile(profile: profile.profile, lists: lists.map(\.profileList))
    }

    struct LoadedProfileList: Decodable, Sendable {
        let listID: UUID
        let shareToken: String
        let details: ListDetailsRow
        let owner: ProfileSummaryRow?

        enum CodingKeys: String, CodingKey {
            case listID = "list_id"
            case shareToken = "share_token"
            case details
            case owner
        }

        var profileList: ProfileList {
            ProfileList(
                id: ListID(rawValue: listID),
                shareLink: .shareLink(token: shareToken),
                details: details.listDetails,
                owner: owner?.summary
            )
        }
    }
}
