import Foundation

/// A fake `Transcriber` conformance: no recording, no network, no on-device model. Scripted with a
/// queue of results so a test can drive deterministic transcripts (or failures) independent of any
/// real transcription call — mirrors `FakeEntryExtractor`'s own shape.
actor FakeTranscriber: Transcriber {
    private(set) var receivedAudioFileURLs: [URL] = []
    private var results: [Result<String, Error>]

    /// - Parameter results: what successive `transcribe` calls return, consumed in order. Empty by
    ///   default, in which case every call throws `FakeTranscriberError.noScriptedResult`.
    init(results: [Result<String, Error>] = []) {
        self.results = results
    }

    func transcribe(audioFileURL: URL) async throws -> String {
        receivedAudioFileURLs.append(audioFileURL)
        guard !results.isEmpty else {
            throw FakeTranscriberError.noScriptedResult
        }
        return try results.removeFirst().get()
    }
}

enum FakeTranscriberError: Error {
    /// `transcribe` was called with no scripted result left to return.
    case noScriptedResult
}
