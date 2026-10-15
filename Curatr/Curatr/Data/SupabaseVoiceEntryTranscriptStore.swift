import Foundation
import Supabase

/// The real `VoiceEntryTranscriptStore`: sends a queued on-device transcript through the
/// `save_offline_voice_entry_transcript` RPC. Not a plain insert, because `voice_entry_transcript`
/// has no client write policy at all; the function keys the row to the caller and writes each id
/// at most once (see its migration). Requires an `AccountSession` to construct, exactly like
/// `SupabaseVoiceEntryConsentStore`.
actor SupabaseVoiceEntryTranscriptStore: VoiceEntryTranscriptStore {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    /// `queued.accountID` is never sent — the function uses the session's own Account, so a queued
    /// transcript can only ever land on the Account whose session drains it.
    func save(_ queued: QueuedVoiceEntryTranscript) async throws {
        try await client
            .rpc("save_offline_voice_entry_transcript", params: SaveParams(queued: queued))
            .execute()
    }
}

private struct SaveParams: Encodable {
    let id: UUID
    let transcript: String
    let createdAt: String

    init(queued: QueuedVoiceEntryTranscript) {
        id = queued.id
        transcript = queued.transcript
        // A string rather than a `Date`, so the timestamp's wire format doesn't depend on whichever
        // date strategy the client's encoder happens to use.
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        createdAt = formatter.string(from: queued.transcribedAt)
    }

    enum CodingKeys: String, CodingKey {
        case id = "p_id"
        case transcript = "p_transcript"
        case createdAt = "p_created_at"
    }
}
