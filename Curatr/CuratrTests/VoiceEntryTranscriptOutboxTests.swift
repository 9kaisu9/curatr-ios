import XCTest
@testable import Curatr

/// `VoiceEntryTranscriptOutbox` against a real file and `FakeVoiceEntryTranscriptStore`: a
/// transcript from the on-device fallback waits on the device, across app termination, until a
/// drain sends it, and is forgotten only once it has been (#98). The server half — at most one row
/// per queued id, keyed to the caller — is `save_offline_voice_entry_transcript.test.sql`'s.
final class VoiceEntryTranscriptOutboxTests: XCTestCase {
    private let author = AccountID(rawValue: UUID())
    private let otherAccount = AccountID(rawValue: UUID())
    private var fileURL: URL!

    override func setUp() {
        fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    func testAQueuedTranscriptSurvivesTheAppBeingTerminated() async throws {
        let transcribedAt = Date(timeIntervalSince1970: 1_790_000_000)
        try await VoiceEntryTranscriptOutbox(fileURL: fileURL)
            .enqueue("Great pasta at Padella", for: author, transcribedAt: transcribedAt)

        let relaunched = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        let queued = await relaunched.queued()

        XCTAssertEqual(queued.map(\.transcript), ["Great pasta at Padella"])
        XCTAssertEqual(queued.map(\.accountID), [author])
        XCTAssertEqual(queued.map(\.transcribedAt), [transcribedAt])
    }

    func testDrainingSendsEveryQueuedTranscriptInOrderAndForgetsThem() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("first", for: author)
        try await outbox.enqueue("second", for: author)
        let queuedIDs = await outbox.queued().map(\.id)
        let store = FakeVoiceEntryTranscriptStore()

        await outbox.drain(for: author, to: store)

        let saved = await store.saved
        XCTAssertEqual(saved.map(\.transcript), ["first", "second"])
        XCTAssertEqual(saved.map(\.id), queuedIDs)
        let remaining = await outbox.queued()
        XCTAssertTrue(remaining.isEmpty)
        let remainingAfterRelaunch = await VoiceEntryTranscriptOutbox(fileURL: fileURL).queued()
        XCTAssertTrue(remainingAfterRelaunch.isEmpty)
    }

    func testAFailedSendKeepsThatTranscriptAndEverythingAfterItForTheNextDrain() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("sent", for: author)
        try await outbox.enqueue("still offline", for: author)
        try await outbox.enqueue("behind it", for: author)
        let store = FakeVoiceEntryTranscriptStore(results: [.success(()), .failure(URLError(.notConnectedToInternet))])

        await outbox.drain(for: author, to: store)

        let saved = await store.saved
        XCTAssertEqual(saved.map(\.transcript), ["sent"])
        let remaining = await VoiceEntryTranscriptOutbox(fileURL: fileURL).queued()
        XCTAssertEqual(remaining.map(\.transcript), ["still offline", "behind it"])
    }

    func testARetriedTranscriptIsSentUnderTheSameIDSoTheServerWritesItOnce() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("Great pasta at Padella", for: author)
        let store = FakeVoiceEntryTranscriptStore(results: [.failure(URLError(.timedOut))])

        await outbox.drain(for: author, to: store)
        await outbox.drain(for: author, to: store)

        let attemptedIDs = await store.attempted.map(\.id)
        XCTAssertEqual(attemptedIDs.count, 2)
        XCTAssertEqual(Set(attemptedIDs).count, 1)
    }

    func testADrainSendsOnlyTheSignedInAccountsTranscripts() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("mine", for: author)
        try await outbox.enqueue("theirs", for: otherAccount)
        let store = FakeVoiceEntryTranscriptStore()

        await outbox.drain(for: author, to: store)

        let saved = await store.saved
        XCTAssertEqual(saved.map(\.transcript), ["mine"])
        let remaining = await outbox.queued()
        XCTAssertEqual(remaining.map(\.transcript), ["theirs"])
        XCTAssertEqual(remaining.map(\.accountID), [otherAccount])
    }

    func testOverlappingDrainsSendEachTranscriptOnce() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("first", for: author)
        try await outbox.enqueue("second", for: author)
        let store = FakeVoiceEntryTranscriptStore()

        async let one: Void = outbox.drain(for: author, to: store)
        async let two: Void = outbox.drain(for: author, to: store)
        _ = await (one, two)

        let attempted = await store.attempted
        XCTAssertEqual(attempted.map(\.transcript), ["first", "second"])
    }

    func testAnUnreadableQueueFileStartsEmptyRatherThanFailingEveryVoiceEntry() async throws {
        try Data("not json".utf8).write(to: fileURL)
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)

        try await outbox.enqueue("Great pasta at Padella", for: author)

        let queued = await VoiceEntryTranscriptOutbox(fileURL: fileURL).queued()
        XCTAssertEqual(queued.map(\.transcript), ["Great pasta at Padella"])
    }

    /// Account Deletion erases an Account's transcripts the moment it's requested (#95), the ones
    /// still waiting on this device included.
    func testForgettingAnAccountErasesOnlyItsQueuedTranscriptsForGood() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        try await outbox.enqueue("leaving", for: author)
        try await outbox.enqueue("staying", for: otherAccount)

        await outbox.forget(author)

        let remaining = await outbox.queued()
        XCTAssertEqual(remaining.map(\.transcript), ["staying"])
        let remainingAfterRelaunch = await VoiceEntryTranscriptOutbox(fileURL: fileURL).queued()
        XCTAssertEqual(remainingAfterRelaunch.map(\.transcript), ["staying"])
    }
}
