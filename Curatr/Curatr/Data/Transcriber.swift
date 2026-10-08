import Foundation

/// The boundary between a recorded Voice Entry and its transcript. Two conformances exist:
/// `SupabaseTranscriber`, the primary cloud path (via the `transcribe-audio` Edge Function), and
/// `AppleOnDeviceTranscriber`, an offline fallback whose audio never leaves the device (its
/// transcript reaches the server later, via `OutboxingTranscriber`). `VoiceEntryRecorder` chooses
/// between them by reachability, not the caller — see its own `transcribe(audioFileURL:
/// transcriber:fallbackTranscriber:)`.
protocol Transcriber: Sendable {
    /// Transcribes the audio recorded at `audioFileURL`. The file itself is never retained by this
    /// call once it returns — only the transcript text is, matching Voice Entry's "the recording
    /// itself is never retained" rule (`CONTEXT.md`).
    func transcribe(audioFileURL: URL) async throws -> String
}
