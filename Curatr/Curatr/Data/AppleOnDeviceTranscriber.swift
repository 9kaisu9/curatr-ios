import Foundation
import Speech

/// The offline fallback `Transcriber`: runs Apple's on-device `SpeechAnalyzer`/`SpeechTranscriber`
/// against an already-recorded file. Used only once the primary cloud path
/// (`SupabaseTranscriber`) has failed specifically on connectivity — by then the recording already
/// exists, so this transcribes the same file after the fact rather than needing a live microphone
/// stream of its own. Installs the same locale asset a first-ever Voice Entry would need
/// regardless of path; a device that already has it (from a previous fallback, or from before
/// cloud transcription existed) pays nothing extra here. If the asset isn't installed and there's
/// genuinely no network — the same condition that sent us to this fallback in the first place —
/// installation itself fails, and that failure is left to propagate rather than concealed: there is
/// nothing else to fall back to. Verified by running the Add Entry screen with the network
/// disabled, never by unit test — see `VoiceEntryRecorder`'s own header.
actor AppleOnDeviceTranscriber: Transcriber {
    func transcribe(audioFileURL: URL) async throws -> String {
        // Cloud transcription (the primary path) has no locale restriction of its own; this
        // fallback does, since it's `SpeechTranscriber` underneath — the same 30-locale list that
        // used to gate the whole feature, per `VoiceEntryLocale`'s own header.
        guard VoiceEntryLocale.isSupportedOnThisDevice else {
            throw AppleOnDeviceTranscriberError.unsupportedLocale
        }

        let transcriber = SpeechTranscriber(locale: VoiceEntryLocale.deviceSpokenLocale, preset: .transcription)
        try await installAssetIfNeeded(for: transcriber)

        let audioFile = try AVAudioFile(forReading: audioFileURL)
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        async let transcription = Self.collectFinalText(from: transcriber)

        if let lastSample = try await analyzer.analyzeSequence(from: audioFile) {
            try await analyzer.finalizeAndFinish(through: lastSample)
        } else {
            await analyzer.cancelAndFinishNow()
        }

        return try await transcription
    }

    private static func collectFinalText(from transcriber: SpeechTranscriber) async throws -> String {
        var text = ""
        for try await result in transcriber.results where result.isFinal {
            text += String(result.text.characters)
        }
        return text
    }

    private func installAssetIfNeeded(for transcriber: SpeechTranscriber) async throws {
        guard await AssetInventory.status(forModules: [transcriber]) != .installed else { return }
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { return }
        try await request.downloadAndInstall()
    }
}

enum AppleOnDeviceTranscriberError: Equatable, Sendable, Error {
    /// The device's spoken locale isn't one of `SpeechTranscriber`'s 30 supported locales — the
    /// cloud path (which has no such restriction) already failed on connectivity, so there is
    /// genuinely nothing left to fall back to for this locale while offline.
    case unsupportedLocale
}

extension AppleOnDeviceTranscriberError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unsupportedLocale:
            return "Couldn't transcribe offline in this language. Check your connection and try again."
        }
    }
}
