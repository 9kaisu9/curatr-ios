import Foundation

/// A fake `VoiceEntryTranscriptStore`: no network, no backend. Records every attempt, and keeps
/// each id once the way the real function does. Scripted with a queue of results so a test can
/// make chosen sends fail; with none left, every send succeeds.
actor FakeVoiceEntryTranscriptStore: VoiceEntryTranscriptStore {
    /// Every `save` call, in order, including ones that failed.
    private(set) var attempted: [QueuedVoiceEntryTranscript] = []
    /// What was actually kept, one per id.
    private(set) var saved: [QueuedVoiceEntryTranscript] = []
    private var results: [Result<Void, Error>]

    init(results: [Result<Void, Error>] = []) {
        self.results = results
    }

    func save(_ queued: QueuedVoiceEntryTranscript) async throws {
        attempted.append(queued)
        if !results.isEmpty {
            try results.removeFirst().get()
        }
        if !saved.contains(where: { $0.id == queued.id }) {
            saved.append(queued)
        }
    }
}
