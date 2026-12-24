import XCTest
@testable import Curatr

/// Covers `VoiceEntryRecorder.transcribe(audioFileURL:transcriber:fallbackTranscriber:)` in
/// isolation — the one piece of `VoiceEntryRecorder` that doesn't need real audio hardware, since it
/// takes both dependencies as `Transcriber` and can be driven entirely by `FakeTranscriber`. See
/// `VoiceEntryRecorder`'s own header for why everything else in that type is hardware-verified only.
final class VoiceEntryRecorderTranscribeFallbackTests: XCTestCase {
    private let audioFileURL = URL(fileURLWithPath: "/tmp/recording.m4a")

    func testUsesThePrimaryTranscriberWhenItSucceeds() async throws {
        let primary = FakeTranscriber(results: [.success("Great pasta at Padella")])
        let fallback = FakeTranscriber(results: [.success("should never be used")])

        let result = try await VoiceEntryRecorder.transcribe(
            audioFileURL: audioFileURL,
            transcriber: primary,
            fallbackTranscriber: fallback
        )

        XCTAssertEqual(result, "Great pasta at Padella")
        let fallbackCalls = await fallback.receivedAudioFileURLs
        XCTAssertTrue(fallbackCalls.isEmpty)
    }

    func testFallsBackToOnDeviceOnlyOnNetworkUnavailable() async throws {
        let primary = FakeTranscriber(results: [.failure(TranscriberError.networkUnavailable)])
        let fallback = FakeTranscriber(results: [.success("Great pasta at Padella")])

        let result = try await VoiceEntryRecorder.transcribe(
            audioFileURL: audioFileURL,
            transcriber: primary,
            fallbackTranscriber: fallback
        )

        XCTAssertEqual(result, "Great pasta at Padella")
        let fallbackCalls = await fallback.receivedAudioFileURLs
        XCTAssertEqual(fallbackCalls, [audioFileURL])
    }

    func testDoesNotFallBackOnAnExhaustedAllowanceSinceExtractionIsGatedTheSameWayRegardless() async {
        let primary = FakeTranscriber(results: [.failure(TranscriberError.quotaExhausted)])
        let fallback = FakeTranscriber(results: [.success("should never be used")])

        do {
            _ = try await VoiceEntryRecorder.transcribe(
                audioFileURL: audioFileURL,
                transcriber: primary,
                fallbackTranscriber: fallback
            )
            XCTFail("Expected transcribe to throw")
        } catch TranscriberError.quotaExhausted {
            // expected
        } catch {
            XCTFail("Expected quotaExhausted, got \(error)")
        }
        let fallbackCalls = await fallback.receivedAudioFileURLs
        XCTAssertTrue(fallbackCalls.isEmpty)
    }

    func testDoesNotFallBackOnAGenericTranscriptionFailure() async {
        let primary = FakeTranscriber(results: [.failure(TranscriberError.transcriptionFailed)])
        let fallback = FakeTranscriber(results: [.success("should never be used")])

        do {
            _ = try await VoiceEntryRecorder.transcribe(
                audioFileURL: audioFileURL,
                transcriber: primary,
                fallbackTranscriber: fallback
            )
            XCTFail("Expected transcribe to throw")
        } catch TranscriberError.transcriptionFailed {
            // expected
        } catch {
            XCTFail("Expected transcriptionFailed, got \(error)")
        }
        let fallbackCalls = await fallback.receivedAudioFileURLs
        XCTAssertTrue(fallbackCalls.isEmpty)
    }

    func testPropagatesAFallbackFailureWhenBothTranscribersFail() async {
        let primary = FakeTranscriber(results: [.failure(TranscriberError.networkUnavailable)])
        let fallback = FakeTranscriber(results: [.failure(AppleOnDeviceTranscriberError.unsupportedLocale)])

        do {
            _ = try await VoiceEntryRecorder.transcribe(
                audioFileURL: audioFileURL,
                transcriber: primary,
                fallbackTranscriber: fallback
            )
            XCTFail("Expected transcribe to throw")
        } catch AppleOnDeviceTranscriberError.unsupportedLocale {
            // expected
        } catch {
            XCTFail("Expected unsupportedLocale, got \(error)")
        }
    }

    /// Offline with no speech model downloaded yet, the system's own error comes back — text no one
    /// using the app could act on. What's actually wrong is the connection.
    func testASystemFailureOnDeviceIsReportedAsTheConnection() async {
        let primary = FakeTranscriber(results: [.failure(TranscriberError.networkUnavailable)])
        let systemError = NSError(domain: "SFSpeechErrorDomain", code: 15)
        let fallback = FakeTranscriber(results: [.failure(systemError)])

        do {
            _ = try await VoiceEntryRecorder.transcribe(
                audioFileURL: audioFileURL,
                transcriber: primary,
                fallbackTranscriber: fallback
            )
            XCTFail("Expected transcribe to throw")
        } catch {
            XCTAssertEqual(error as? TranscriberError, .networkUnavailable)
        }
    }
}
