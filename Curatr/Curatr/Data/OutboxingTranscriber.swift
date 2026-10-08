import Foundation

/// Wraps Voice Entry's on-device fallback `Transcriber` so whatever it transcribes is also queued
/// in `VoiceEntryTranscriptOutbox` for the server (#98), the way the cloud path's
/// `transcribe-audio` stores its own on the spot. The caller gets exactly what the wrapped
/// `Transcriber` returned or threw, so `VoiceEntryRecorder` and the Add Entry screen are unchanged:
/// a failed transcription queues nothing, and a transcript that couldn't be queued is still
/// returned — losing it from retention is better than failing a Voice Entry the user can see.
struct OutboxingTranscriber: Transcriber {
    let wrapped: Transcriber
    let outbox: VoiceEntryTranscriptOutbox
    let accountID: AccountID

    init(wrapping wrapped: Transcriber, outbox: VoiceEntryTranscriptOutbox, accountID: AccountID) {
        self.wrapped = wrapped
        self.outbox = outbox
        self.accountID = accountID
    }

    func transcribe(audioFileURL: URL) async throws -> String {
        let transcript = try await wrapped.transcribe(audioFileURL: audioFileURL)
        // No speech, nothing worth keeping: the same rule as `transcribe-audio`'s
        // `persistTranscript`.
        if !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try? await outbox.enqueue(transcript, for: accountID)
        }
        return transcript
    }
}
