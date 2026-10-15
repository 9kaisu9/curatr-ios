import Foundation
import Supabase

/// The real `VoiceEntryConsentStore`: reads and writes `voice_entry_consent` directly via
/// PostgREST — a single-row-per-Account table with no update path, so "record a decision" is
/// always a plain insert. Requires an `AccountSession` to construct, exactly like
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

    /// `account_id` is never sent — the table's own `default auth.uid()` sets it server-side, so
    /// RLS's insert policy never has to trust a client-supplied Account id.
    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws {
        try await client
            .from("voice_entry_consent")
            .insert(ConsentInsert(accepted: status == .accepted))
            .execute()
    }
}

private struct ConsentRow: Decodable {
    let accepted: Bool
}

private struct ConsentInsert: Encodable {
    let accepted: Bool
}
