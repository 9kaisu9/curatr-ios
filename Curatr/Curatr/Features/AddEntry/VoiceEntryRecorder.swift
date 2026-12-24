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
/// recording is captured and sent. `.recording` carries no growing transcript, a deliberate trade
/// for cloud transcription's better accuracy on proper nouns at a fraction of streaming's cost —
/// see the ticket's Testing Decisions for the research this traded off against. What it does carry
/// is the microphone's live `levels` and the `elapsed` time, so the screen shows it's hearing you;
/// `VoiceEntryRecordingClock` holds the rules both are read through.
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
        /// Nothing recording — before the first tap, after a discard, and once a proposal is back.
        case ready
        /// Microphone access was refused; only Settings can change that now.
        case microphoneDenied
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

    /// How many level samples the waveform keeps — its width in bars.
    static let levelCount = 48
    private static let levelSampleInterval: Duration = .milliseconds(60)

    private(set) var state: State
    /// The microphone's most recent levels, oldest first, each 0–1; flat while not recording.
    private(set) var levels = Array(repeating: 0.0, count: levelCount)
    private(set) var elapsed: TimeInterval = 0
    /// The transcript from the most recent recording, once transcription has finished — set before
    /// extraction runs, so a caller can show it (e.g. while extraction is still in flight, or
    /// alongside the proposed fields afterward) without waiting on the whole pipeline. Empty before
    /// the first recording and while transcription itself is still in progress.
    private(set) var transcript = ""
    /// Why the last transcription failed, when it did — so a screen other than Voice Entry's
    /// (Describe a List, #245) can say it in its own words.
    private(set) var transcriptionError: TranscriberError?

    private var audioRecorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var meteringTask: Task<Void, Never>?

    /// Starts `.microphoneDenied` when access was already refused, so the screen can say so before
    /// a tap rather than after one.
    init() {
        state = AVAudioApplication.shared.recordPermission == .denied ? .microphoneDenied : .ready
    }

    /// Starts a fresh recording: requests microphone permission, then captures audio to a
    /// temporary `.m4a` file. Nothing is transcribed until `stopRecording` — there is no live
    /// partial transcript in the cloud-primary design (see this type's header).
    func startRecording() async {
        state = .ready
        transcript = ""
        recordingURL = nil
        resetMeters()

        guard await requestMicrophonePermission() else {
            state = .microphoneDenied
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
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
                return
            }

            audioRecorder = recorder
            recordingURL = url
            state = .recording
            startMetering(recorder)
        } catch {
            state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
        }
    }

    /// Stops recording, transcribes it (cloud-first, on-device fallback on a connectivity failure),
    /// and sends the result to `extractor`, returning the proposed `EntryDraft` on success or `nil`
    /// after moving `state` to `.failed`.
    func stopRecording(
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        extractor: EntryExtractor
    ) async -> EntryDraft? {
        guard await stopAndTranscribe(transcriber: transcriber, fallbackTranscriber: fallbackTranscriber) != nil else {
            return nil
        }
        return await runExtraction(schema: schema, alreadyFilled: alreadyFilled, writingStyle: writingStyle, extractor: extractor)
    }

    /// Stops recording and transcribes it (cloud-first, on-device fallback on a connectivity
    /// failure), returning the transcript — or `nil` after moving `state` to `.failed`. On its own,
    /// it's how a List is described aloud (#245), with no Entry to extract. `state` stays
    /// `.processing` once the transcript is in, for whatever the caller does with it next.
    func stopAndTranscribe(transcriber: Transcriber, fallbackTranscriber: Transcriber) async -> String? {
        stopCapture()
        guard let recordingURL else {
            state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
            return nil
        }
        defer {
            try? FileManager.default.removeItem(at: recordingURL)
            self.recordingURL = nil
        }

        state = .processing
        transcriptionError = nil
        do {
            transcript = try await Self.transcribe(
                audioFileURL: recordingURL,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber
            )
            return transcript
        } catch {
            transcriptionError = error as? TranscriberError
            state = .failed(message: error.localizedDescription, canRetryExtraction: false)
            return nil
        }
    }

    /// Re-runs extraction against the transcript already captured, without re-recording or
    /// re-transcribing — the mitigation for a flaky connection story 26 asks for.
    func retryExtraction(
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle,
        extractor: EntryExtractor
    ) async -> EntryDraft? {
        await runExtraction(schema: schema, alreadyFilled: alreadyFilled, writingStyle: writingStyle, extractor: extractor)
    }

    /// Holds the recording (and its clock) still — while "Discard recording?" is up, so the
    /// two-minute stop can't send it from under the question.
    func pauseRecording() {
        guard state == .recording else { return }
        audioRecorder?.pause()
    }

    func resumeRecording() {
        guard state == .recording else { return }
        audioRecorder?.record()
    }

    /// Re-reads microphone access after a trip to Settings: allowing it there frees a screen stuck
    /// on "Open Settings" without reopening it.
    func refreshMicrophonePermission() {
        guard state == .microphoneDenied, AVAudioApplication.shared.recordPermission != .denied else { return }
        state = .ready
    }

    /// Throws the recording in progress away: nothing is transcribed, so nothing is sent and no
    /// Voice Entry is used.
    func discardRecording() {
        stopCapture()
        if let recordingURL {
            try? FileManager.default.removeItem(at: recordingURL)
        }
        recordingURL = nil
        state = .ready
    }

    /// Tries `transcriber` first; falls back to `fallbackTranscriber` only on
    /// `TranscriberError.networkUnavailable`. A system error from the fallback — its speech model
    /// can't be downloaded offline, usually — is reported as the connection failure that led to it,
    /// rather than in the system's own words. Not private, and taking both dependencies as the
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
            do {
                return try await fallbackTranscriber.transcribe(audioFileURL: audioFileURL)
            } catch let error as AppleOnDeviceTranscriberError {
                throw error
            } catch {
                throw TranscriberError.networkUnavailable
            }
        }
    }

    private func runExtraction(
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle,
        extractor: EntryExtractor
    ) async -> EntryDraft? {
        state = .processing
        do {
            let entry = try await extractor.extract(
                transcript: transcript,
                schema: schema,
                alreadyFilled: alreadyFilled,
                writingStyle: writingStyle
            )
            state = .ready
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

    private func stopCapture() {
        meteringTask?.cancel()
        meteringTask = nil
        audioRecorder?.stop()
        audioRecorder = nil
        resetMeters()
    }

    private func resetMeters() {
        levels = Array(repeating: 0, count: Self.levelCount)
        elapsed = 0
    }

    /// Samples `recorder`'s level and time until recording stops, sliding each new level onto the
    /// end of `levels`.
    private func startMetering(_ recorder: AVAudioRecorder) {
        meteringTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.state == .recording else { return }
                recorder.updateMeters()
                let level = VoiceEntryRecordingClock.level(fromDecibels: recorder.averagePower(forChannel: 0))
                self.levels = Array(self.levels.dropFirst()) + [level]
                self.elapsed = recorder.currentTime
                try? await Task.sleep(for: Self.levelSampleInterval)
            }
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
