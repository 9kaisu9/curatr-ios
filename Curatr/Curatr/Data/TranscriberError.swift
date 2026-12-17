import Foundation
import Supabase

/// What `SupabaseTranscriber.transcribe` throws on failure. `VoiceEntryRecorder` uses `.classify`'s
/// distinction between `.networkUnavailable` and everything else to decide whether falling back to
/// on-device transcription is worth attempting: a connectivity problem might not exist on-device,
/// but an exhausted allowance or a server error will fail identically either way, since the
/// extraction step right after transcription is gated by that same allowance regardless of which
/// Transcriber produced the text.
enum TranscriberError: Equatable, Sendable {
    case quotaExhausted
    case networkUnavailable
    case transcriptionFailed
    /// Describing a List aloud past the day's List Proposals (#245): a 429, never charged.
    case dailyLimitReached(limit: Int?)

    /// The transcription Edge Function returns its quota-exhausted rejection as a plain 402,
    /// exactly like `extract-entry` does — `FunctionsClient.invoke` surfaces it as
    /// `FunctionsError.httpError(code: 402, _)`. A `URLError` naming an actual connectivity
    /// problem becomes `.networkUnavailable`; everything else (a decoding failure, a relay error,
    /// a 400/401/502) is `.transcriptionFailed`.
    static func classify(_ error: Error) -> TranscriberError {
        if case let FunctionsError.httpError(code, _) = error, code == 402 {
            return .quotaExhausted
        }
        if case let FunctionsError.httpError(code, data) = error, code == 429 {
            return .dailyLimitReached(limit: ListProposerError.limit(in: data))
        }
        if let urlError = error as? URLError, connectivityCodes.contains(urlError.code) {
            return .networkUnavailable
        }
        return .transcriptionFailed
    }

    private static let connectivityCodes: Set<URLError.Code> = [
        .notConnectedToInternet,
        .networkConnectionLost,
        .timedOut,
        .cannotConnectToHost,
        .cannotFindHost,
        .dataNotAllowed,
    ]
}

extension TranscriberError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .quotaExhausted:
            return "You're out of Voice Entries for now. Try typing this one instead."
        case .networkUnavailable:
            return "Couldn't reach Curatr to transcribe. Check your connection and try again."
        case .transcriptionFailed:
            return "Couldn't transcribe your Voice Entry. Check your connection and try again."
        case .dailyLimitReached(let limit):
            return ListProposerError.dailyLimitReached(limit: limit).errorDescription
        }
    }
}
