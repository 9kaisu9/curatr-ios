import Foundation
import Supabase

/// The real `ProfileRepository` against Postgres (#91). The Account's own Profile is a plain
/// `profile` row, which RLS lets it read and — those three columns only — write; anyone else's is
/// `load_profile`, which shapes what a Profile shows.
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

    func loadOwnProfile() async throws -> Profile {
        do {
            if let row = try await ownRow() { return row.profile }
            // An Account whose first sign-in couldn't create its Profile gets it now.
            try await client.rpc("ensure_profile").execute()
            guard let row = try await ownRow() else { throw ProfileRepositoryError.loadFailed }
            return row.profile
        } catch {
            throw ProfileRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }

    func saveOwnProfile(_ edit: ProfileEdit) async throws -> Profile {
        do {
            let rows: [ProfileRow] = try await client
                .from("profile")
                .update(ProfileEditRow(edit: edit))
                .eq("account_id", value: try signedInAccountID())
                .select(ProfileRow.columns)
                .execute()
                .value
            guard let row = rows.first else { throw ProfileRepositoryError.saveFailed }
            return row.profile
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

    private func ownRow() async throws -> ProfileRow? {
        let rows: [ProfileRow] = try await client
            .from("profile")
            .select(ProfileRow.columns)
            .eq("account_id", value: try signedInAccountID())
            .execute()
            .value
        return rows.first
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

/// A `profile` row, or `load_profile`'s answer minus its Lists: the same keys either way.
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
