import Foundation
import Supabase

/// The real `VoiceEntryConsentStore`: reads `voice_entry_consent` directly via PostgREST — one row
/// per Account — and records a decision through `set_voice_entry_consent`, the only way to change
/// one. Requires an `AccountSession` to construct, exactly like
/// `SupabaseEntryRepository`, so it authenticates independently of `SupabaseConfig.client`'s own
/// live session.
actor SupabaseVoiceEntryConsentStore: VoiceEntryConsentStore {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func status(for accountID: AccountID) async throws -> VoiceEntryConsentStatus? {
        let rows: [ConsentRow] = try await client
            .from("voice_entry_consent")
            .select("accepted")
            .eq("account_id", value: accountID.rawValue)
            .execute()
            .value
        guard let row = rows.first else { return nil }
        return row.accepted ? .accepted : .declined
    }

    func coversListProposals(for accountID: AccountID) async throws -> Bool {
        let rows: [ConsentRow] = try await client
            .from("voice_entry_consent")
            .select("accepted, covers_list_proposals")
            .eq("account_id", value: accountID.rawValue)
            .execute()
            .value
        guard let row = rows.first else { return false }
        return row.accepted && row.coversListProposals == true
    }

    /// `set_voice_entry_consent` keys the decision to the signed-in Account server-side, so no
    /// client-picked Account id is ever trusted, and replaces any earlier one: "Not now" can become
    /// "Allow", and consent can be withdrawn (#197).
    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws {
        do {
            try await client
                .rpc("set_voice_entry_consent", params: ConsentParams(accepted: status == .accepted, coversListProposals: true))
                .execute()
        } catch {
            throw VoiceEntryConsentError.notSaved
        }
    }
}

private struct ConsentRow: Decodable {
    let accepted: Bool
    /// Only selected by `coversListProposals`.
    var coversListProposals: Bool?

    enum CodingKeys: String, CodingKey {
        case accepted
        case coversListProposals = "covers_list_proposals"
    }
}

/// The decision, always on the consent as this app words it: Voice Entry and Describe a List (#245).
private struct ConsentParams: Encodable {
    let accepted: Bool
    let coversListProposals: Bool

    enum CodingKeys: String, CodingKey {
        case accepted = "p_accepted"
        case coversListProposals = "p_covers_list_proposals"
    }
}
