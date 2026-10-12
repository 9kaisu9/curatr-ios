import Foundation

/// Where a Voice Entry transcript from the on-device fallback waits for a server (#98). The
/// fallback (`AppleOnDeviceTranscriber`) runs precisely when the cloud call couldn't connect, so
/// there's nowhere to send its transcript at the moment it exists — yet Voice Entry keeps every
/// transcript server-side (`CONTEXT.md`), not only the cloud path's. This holds each one in a file,
/// so it survives the app being terminated, until `drain` hands it to a `VoiceEntryTranscriptStore`.
///
/// A transcript is forgotten only after its send succeeds. The reverse failure — sent, then the app
/// terminated before forgetting it — sends it again on the next drain under the same id, which the
/// server writes at most once (`save_offline_voice_entry_transcript`).
///
/// Each transcript belongs to the Account that spoke it and drains only to a session for that
/// Account; another Account's stay queued until it signs in on this device again.
actor VoiceEntryTranscriptOutbox {
    /// The app's one outbox, in Application Support: not a cache the system may purge, and readable
    /// after first unlock, so a drain can run whenever connectivity returns.
    static let shared = VoiceEntryTranscriptOutbox(
        fileURL: URL.applicationSupportDirectory.appendingPathComponent("VoiceEntryTranscriptOutbox.json")
    )

    private let fileURL: URL
    /// The file's contents, read on first use. Kept in memory as the truth for this session, so a
    /// failed write never makes a transcript look sent or lost before the app ends.
    private var cached: [QueuedVoiceEntryTranscript]?
    private var drainingAccountIDs: Set<AccountID> = []

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    func queued() -> [QueuedVoiceEntryTranscript] {
        items
    }

    /// Queues `transcript` for `accountID`. Throws if it couldn't be written to disk, though it is
    /// still queued for the rest of this session.
    func enqueue(_ transcript: String, for accountID: AccountID, transcribedAt: Date = .now) throws {
        items.append(QueuedVoiceEntryTranscript(
            id: UUID(),
            accountID: accountID,
            transcript: transcript,
            transcribedAt: transcribedAt
        ))
        try persist()
    }

    /// Sends `accountID`'s queued transcripts to `store` oldest first, forgetting each once sent.
    /// Stops at the first failure — almost always connectivity, which the next one would hit too —
    /// leaving it and everything behind it for the next drain. A drain already running for
    /// `accountID` makes this one a no-op, so overlapping triggers never send anything twice.
    func drain(for accountID: AccountID, to store: VoiceEntryTranscriptStore) async {
        guard drainingAccountIDs.insert(accountID).inserted else { return }
        defer { drainingAccountIDs.remove(accountID) }

        while let next = items.first(where: { $0.accountID == accountID }) {
            do {
                try await store.save(next)
            } catch {
                return
            }
            items.removeAll { $0.id == next.id }
            // A write that fails here only means this one is sent again next launch, harmlessly.
            try? persist()
        }
    }

    /// Erases every transcript `accountID` has waiting here, unsent: Account Deletion erases an
    /// Account's transcripts the moment it's asked for (#95), and these are its transcripts too.
    func forget(_ accountID: AccountID) {
        items.removeAll { $0.accountID == accountID }
        // A write that fails here leaves them on disk until the next successful write; they'd
        // drain to a server that drops them on arrival meanwhile.
        try? persist()
    }

    private var items: [QueuedVoiceEntryTranscript] {
        get {
            if let cached { return cached }
            // Missing is the normal empty state; unreadable is treated the same, rather than
            // letting one bad file fail every offline Voice Entry from here on.
            let loaded = (try? Data(contentsOf: fileURL))
                .flatMap { try? JSONDecoder().decode([QueuedVoiceEntryTranscript].self, from: $0) } ?? []
            cached = loaded
            return loaded
        }
        set { cached = newValue }
    }

    private func persist() throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(items)
            .write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
