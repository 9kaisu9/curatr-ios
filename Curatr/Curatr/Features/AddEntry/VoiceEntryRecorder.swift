import Foundation
import Observation
import AVFoundation

/// Orchestrates one Voice Entry recording end to end: capture audio to a temporary file, transcribe
/// it, then hand the final transcript to an `EntryExtractor`. Transcription is cloud-first via a
/// `Transcriber` (`SupabaseTranscriber`, calling the `transcribe-audio` Edge Function) and falls
/// back to on-device transcription (`AppleOnDeviceTranscriber`) only when the cloud call fails
/// specifically on connectivity — never on an exhausted allowance or a server error, which
/// on-device can't fix either, since extraction right after is gated by that same allowance.
///
/// Recording no longer streams a live partial transcript: `SupabaseTranscriber` is a batch call
/// against a recorded file, not a streaming one, so there's nothing to show until the whole
/// recording is captured and sent. `.recording` is a plain "still listening" state rather than one
/// carrying a growing transcript, a deliberate trade for cloud transcription's better accuracy on
/// proper nouns at a fraction of streaming's cost — see the ticket's Testing Decisions for the
/// research this traded off against.
///
/// The recorded file itself is deleted once transcription finishes, succeeding or not — Voice
/// Entry's own rule is that the recording is never retained, only its transcript (`CONTEXT.md`).
///
/// Verified by running the Add Entry screen in the Simulator or on a device — and with the network
/// disabled, to exercise the on-device fallback — never by unit test, except for
/// `transcribe(audioFileURL:transcriber:fallbackTranscriber:)`'s fallback decision itself, which
/// takes `Transcriber` as a protocol for exactly that reason.
@MainActor
@Observable
final class VoiceEntryRecorder {
    enum State: Equatable {
        case idle
        case recording
        case processing
        /// `canRetryExtraction` is true once a transcript already exists (extraction itself
        /// failed, e.g. a network error) so "Retry" can re-run extraction alone (story 26);
        /// false when there's no transcript to retry with — recording never started, or
        /// transcription itself failed — so "Retry" must restart recording from scratch instead.
        case failed(message: String, canRetryExtraction: Bool)
    }

    private static let audioSetupFailureMessage =
        "Curatr couldn't set up audio for a Voice Entry on this device."

    private(set) var state: State = .idle
    /// The transcript from the most recent recording, once transcription has finished — set before
    /// extraction runs, so a caller can show it (e.g. while extraction is still in flight, or
    /// alongside the proposed fields afterward) without waiting on the whole pipeline. Empty before
    /// the first recording and while transcription itself is still in progress.
    private(set) var transcript = ""

    private var audioRecorder: AVAudioRecorder?
    private var recordingURL: URL?

    /// Starts a fresh recording: requests microphone permission, then captures audio to a
    /// temporary `.m4a` file. Nothing is transcribed until `stopRecording` — there is no live
    /// partial transcript in the cloud-primary design (see this type's header).
    func startRecording() async {
        state = .idle
        transcript = ""
        recordingURL = nil

        guard await requestMicrophonePermission() else {
            state = .failed(message: "Curatr needs microphone access to record a Voice Entry.", canRetryExtraction: false)
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.record() else {
                state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
                return
            }

            audioRecorder = recorder
            recordingURL = url
            state = .recording
        } catch {
            state = .failed(message: error.localizedDescription, canRetryExtraction: false)
        }
    }

    /// Stops recording, transcribes it (cloud-first, on-device fallback on a connectivity failure),
    /// and sends the result to `extractor`, returning the proposed `EntryDraft` on success or `nil`
    /// after moving `state` to `.failed`.
    func stopRecording(
        schema: SchemaDraft,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        extractor: EntryExtractor
    ) async -> EntryDraft? {
        audioRecorder?.stop()
        audioRecorder = nil
        guard let recordingURL else {
            state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
            return nil
        }
        defer { try? FileManager.default.removeItem(at: recordingURL) }

        state = .processing
        do {
            transcript = try await Self.transcribe(
                audioFileURL: recordingURL,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber
            )
        } catch {
            state = .failed(message: error.localizedDescription, canRetryExtraction: false)
            return nil
        }

        return await runExtraction(schema: schema, extractor: extractor)
    }

    /// Re-runs extraction against the transcript already captured, without re-recording or
    /// re-transcribing — the mitigation for a flaky connection story 26 asks for.
    func retryExtraction(schema: SchemaDraft, extractor: EntryExtractor) async -> EntryDraft? {
        await runExtraction(schema: schema, extractor: extractor)
    }

    /// Tries `transcriber` first; falls back to `fallbackTranscriber` only on
    /// `TranscriberError.networkUnavailable`. Not private, and taking both dependencies as the
    /// `Transcriber` protocol rather than concrete types, specifically so this decision is testable
    /// with `FakeTranscriber` — everything else in this file needs real hardware.
    static func transcribe(
        audioFileURL: URL,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber
    ) async throws -> String {
        do {
            return try await transcriber.transcribe(audioFileURL: audioFileURL)
        } catch TranscriberError.networkUnavailable {
            return try await fallbackTranscriber.transcribe(audioFileURL: audioFileURL)
        }
    }

    private func runExtraction(schema: SchemaDraft, extractor: EntryExtractor) async -> EntryDraft? {
        state = .processing
        do {
            let entry = try await extractor.extract(transcript: transcript, schema: schema)
            state = .idle
            return entry
        } catch {
            // A quota-exhausted allowance won't change on retry until it resets, so "Retry"
            // isn't offered for it — every other failure (network/server/refusal) is retried
            // from the transcript already captured, per #68's acceptance criteria.
            let canRetry = (error as? EntryExtractorError) != .quotaExhausted
            state = .failed(message: error.localizedDescription, canRetryExtraction: canRetry)
            return nil
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}
