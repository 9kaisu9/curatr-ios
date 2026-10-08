import XCTest
@testable import Curatr

/// `OutboxingTranscriber` around `FakeTranscriber`: what the on-device fallback transcribes is
/// queued for the server, and what it fails to transcribe is not (#98). The caller sees exactly
/// what the wrapped `Transcriber` returned or threw, so Voice Entry itself is unchanged.
final class OutboxingTranscriberTests: XCTestCase {
    private let author = AccountID(rawValue: UUID())
    private let audioFileURL = URL(fileURLWithPath: "/tmp/recording.m4a")
    private var outbox: VoiceEntryTranscriptOutbox!
    private var fileURL: URL!

    override func setUp() {
        fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    func testATranscriptIsReturnedAndQueuedForTheAuthoringAccount() async throws {
        let transcriber = OutboxingTranscriber(
            wrapping: FakeTranscriber(results: [.success("Great pasta at Padella")]),
            outbox: outbox,
            accountID: author
        )

        let transcript = try await transcriber.transcribe(audioFileURL: audioFileURL)

        XCTAssertEqual(transcript, "Great pasta at Padella")
        let queued = await outbox.queued()
        XCTAssertEqual(queued.map(\.transcript), ["Great pasta at Padella"])
        XCTAssertEqual(queued.map(\.accountID), [author])
    }

    func testAFailedTranscriptionQueuesNothingAndStillThrows() async {
        let transcriber = OutboxingTranscriber(
            wrapping: FakeTranscriber(results: [.failure(AppleOnDeviceTranscriberError.unsupportedLocale)]),
            outbox: outbox,
            accountID: author
        )

        do {
            _ = try await transcriber.transcribe(audioFileURL: audioFileURL)
            XCTFail("Expected transcribe to throw")
        } catch AppleOnDeviceTranscriberError.unsupportedLocale {
            // expected
        } catch {
            XCTFail("Expected unsupportedLocale, got \(error)")
        }
        let queued = await outbox.queued()
        XCTAssertTrue(queued.isEmpty)
    }

    /// The cloud path keeps nothing for a recording with no speech in it (`transcribe-audio`'s
    /// `persistTranscript`), so neither does this one.
    func testABlankTranscriptIsReturnedButNotQueued() async throws {
        let transcriber = OutboxingTranscriber(
            wrapping: FakeTranscriber(results: [.success("  \n")]),
            outbox: outbox,
            accountID: author
        )

        let transcript = try await transcriber.transcribe(audioFileURL: audioFileURL)

        XCTAssertEqual(transcript, "  \n")
        let queued = await outbox.queued()
        XCTAssertTrue(queued.isEmpty)
    }
}
