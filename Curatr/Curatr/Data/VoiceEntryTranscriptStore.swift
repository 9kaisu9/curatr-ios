import Foundation

/// A Voice Entry transcript from the on-device fallback, waiting in `VoiceEntryTranscriptOutbox`
/// for a server to keep it on (#98). `id` is minted when it is queued and never changes, so every
/// attempt to send it names the same row and the server writes it at most once.
struct QueuedVoiceEntryTranscript: Codable, Equatable, Sendable {
    let id: UUID
    /// The Account that spoke it: only a session for this Account may send it.
    let accountID: AccountID
    let transcript: String
    let transcribedAt: Date
}

/// The boundary between `VoiceEntryTranscriptOutbox` and where a queued transcript ends up. The
/// real conformance (`SupabaseVoiceEntryTranscriptStore`) writes `voice_entry_transcript` through
/// `save_offline_voice_entry_transcript`, the same table the cloud path's `transcribe-audio`
/// writes directly.
protocol VoiceEntryTranscriptStore: Sendable {
    /// Keeps `queued` against the signed-in Account. Sending one already kept is a no-op, never a
    /// second copy; throwing means it may not have been kept and is safe to send again.
    func save(_ queued: QueuedVoiceEntryTranscript) async throws
}
