import Foundation
import Observation
import Speech
import AVFoundation

/// Thin, untested orchestration over `SpeechTranscriber`: owns starting/stopping it, surfaces its
/// streaming partial transcript to the UI as it arrives, and on stop hands the final transcript to
/// an `EntryExtractor`. It does not own Entitlement/quota checking (server-side truth, not yet
/// built) or the first-use asset download's underlying API — only rendering the download-progress
/// state `SpeechTranscriber` already exposes. Verified by running the Add Entry screen in the
/// Simulator or on a device, never by unit test — see the ticket's Testing Decisions.
@MainActor
@Observable
final class VoiceEntryRecorder {
    enum State: Equatable {
        case idle
        case downloadingAsset(progress: Double)
        case recording(transcript: String)
        case processing
        /// `canRetryExtraction` is true once a transcript already exists (extraction itself
        /// failed, e.g. a network error) so "Retry" can re-run extraction alone (story 26);
        /// false when recording never got far enough to produce one, so "Retry" must restart
        /// recording from scratch instead.
        case failed(message: String, canRetryExtraction: Bool)
    }

    /// Shown when the microphone and the transcriber can't be reconciled onto a common audio
    /// format — nothing the user can act on, so it doesn't pretend otherwise.
    private static let audioSetupFailureMessage =
        "Curatr couldn't set up audio for a Voice Entry on this device."

    private(set) var state: State = .idle

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private let audioEngine = AVAudioEngine()
    private var resultsTask: Task<Void, Never>?
    private var finalizedTranscript = ""
    private var lastTranscript = ""

    /// Starts a fresh recording: installs the transcription language asset if this device hasn't
    /// downloaded it yet, requests microphone permission, then streams microphone audio into
    /// `SpeechTranscriber` and surfaces its results as `state` changes.
    func startRecording() async {
        state = .idle
        finalizedTranscript = ""
        lastTranscript = ""

        let transcriber = SpeechTranscriber(locale: VoiceEntryLocale.deviceSpokenLocale, preset: .progressiveTranscription)
        self.transcriber = transcriber

        do {
            try await installAssetIfNeeded(for: transcriber)

            guard await requestMicrophonePermission() else {
                state = .failed(message: "Curatr needs microphone access to record a Voice Entry.", canRetryExtraction: false)
                return
            }

            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            self.analyzer = analyzer

            let inputNode = audioEngine.inputNode
            // The microphone's native format (typically 48kHz float) isn't one the transcriber
            // accepts: feeding those buffers in raw trips an internal precondition inside
            // `SpeechRecognizerWorker.preRunRecognition()` instead of throwing. The tap itself must
            // stay on the hardware format — `installTapOnBus` raises if handed anything else — so
            // each buffer is converted to the analyzer's format on the way through. Every step here
            // fails closed rather than falling back to the hardware format, since that fallback is
            // the crash.
            let hardwareFormat = inputNode.outputFormat(forBus: 0)
            guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber],
                considering: hardwareFormat
            ) else {
                state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
                return
            }

            /// `nil` means the microphone already delivers the analyzer's format — nothing to
            /// convert. A converter that can't be built is a failure, never a pass-through.
            let converter: AVAudioConverter?
            if analyzerFormat == hardwareFormat {
                converter = nil
            } else if let built = AVAudioConverter(from: hardwareFormat, to: analyzerFormat) {
                converter = built
            } else {
                state = .failed(message: Self.audioSetupFailureMessage, canRetryExtraction: false)
                return
            }

            try await analyzer.prepareToAnalyze(in: analyzerFormat)

            let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
            inputContinuation = continuation

            inputNode.installTap(onBus: 0, bufferSize: 4096, format: hardwareFormat) { buffer, _ in
                guard let converter else {
                    continuation.yield(AnalyzerInput(buffer: buffer))
                    return
                }
                if let converted = convertBuffer(buffer, using: converter) {
                    continuation.yield(AnalyzerInput(buffer: converted))
                }
            }
            try audioEngine.start()

            try await analyzer.start(inputSequence: stream)

            state = .recording(transcript: "")
            resultsTask = Task { [weak self] in
                guard let self else { return }
                do {
                    for try await result in transcriber.results {
                        await self.handle(result)
                    }
                } catch {
                    await self.fail(with: error)
                }
            }
        } catch {
            state = .failed(message: error.localizedDescription, canRetryExtraction: false)
        }
    }

    /// Stops recording and sends the final transcript to `extractor`, returning the proposed
    /// `EntryDraft` on success or `nil` after moving `state` to `.failed`.
    func stopRecording(schema: SchemaDraft, extractor: EntryExtractor) async -> EntryDraft? {
        teardownAudio()
        return await runExtraction(schema: schema, extractor: extractor)
    }

    /// Re-runs extraction against the transcript already captured, without re-recording — the
    /// mitigation for a flaky connection story 26 asks for.
    func retryExtraction(schema: SchemaDraft, extractor: EntryExtractor) async -> EntryDraft? {
        await runExtraction(schema: schema, extractor: extractor)
    }

    private func runExtraction(schema: SchemaDraft, extractor: EntryExtractor) async -> EntryDraft? {
        state = .processing
        do {
            let entry = try await extractor.extract(transcript: lastTranscript, schema: schema)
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

    private func handle(_ result: SpeechTranscriber.Result) async {
        let text = String(result.text.characters)
        if result.isFinal {
            finalizedTranscript += text
        }
        let preview = result.isFinal ? finalizedTranscript : finalizedTranscript + text
        lastTranscript = preview
        if case .recording = state {
            state = .recording(transcript: preview)
        }
    }

    private func fail(with error: Error) async {
        teardownAudio()
        state = .failed(message: error.localizedDescription, canRetryExtraction: false)
    }

    private func teardownAudio() {
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        inputContinuation?.finish()
        inputContinuation = nil
        resultsTask?.cancel()
        resultsTask = nil
    }

    private func installAssetIfNeeded(for transcriber: SpeechTranscriber) async throws {
        guard await AssetInventory.status(forModules: [transcriber]) != .installed else { return }
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { return }

        state = .downloadingAsset(progress: 0)
        let progress = request.progress
        let pollTask = Task { [weak self] in
            while !progress.isFinished, !Task.isCancelled {
                await MainActor.run {
                    self?.state = .downloadingAsset(progress: progress.fractionCompleted)
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        defer { pollTask.cancel() }
        try await request.downloadAndInstall()
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}

/// Free function, not a method: the audio tap block that calls this runs on a realtime audio
/// thread, where `VoiceEntryRecorder`'s `@MainActor` isolation doesn't apply.
///
/// The output buffer is allocated per call rather than allocated once and reused. Reuse would avoid
/// allocating on the realtime thread, but the buffer is handed to `SpeechAnalyzer` through an
/// `AsyncStream` and may still be being read when the next callback lands — a data race in place of
/// a glitch.
private func convertBuffer(
    _ buffer: AVAudioPCMBuffer,
    using converter: AVAudioConverter
) -> AVAudioPCMBuffer? {
    let format = converter.outputFormat
    let ratio = format.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up))
    guard capacity > 0, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
        return nil
    }

    var provided = false
    var conversionError: NSError?
    let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
        if provided {
            inputStatus.pointee = .noDataNow
            return nil
        }
        provided = true
        inputStatus.pointee = .haveData
        return buffer
    }

    guard status != .error, conversionError == nil, output.frameLength > 0 else { return nil }
    return output
}
