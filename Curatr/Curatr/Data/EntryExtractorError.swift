import Foundation
import Supabase

/// What `AddEntryView`'s Voice Entry loop shows when `SupabaseEntryExtractor.extract` fails — kept
/// distinct from a generic extraction failure per #68's acceptance criteria: an exhausted Voice
/// Entry allowance gets its own message (and, since retrying changes nothing until the allowance
/// resets, no retry-from-transcript offer), while every other failure (network/server/refusal)
/// surfaces separately with a retry that reuses the already-captured transcript.
enum EntryExtractorError: Equatable, Sendable {
    case quotaExhausted
    case extractionFailed

    /// The extraction Edge Function (#67) returns its quota-exhausted rejection as a plain 402,
    /// which `FunctionsClient.invoke` surfaces as `FunctionsError.httpError(code: 402, _)`.
    /// Everything else — 401/400/502, a relay error, a decoding failure — is a plain
    /// `.extractionFailed`.
    static func classify(_ error: Error) -> EntryExtractorError {
        if case let FunctionsError.httpError(code, _) = error, code == 402 {
            return .quotaExhausted
        }
        return .extractionFailed
    }
}

extension EntryExtractorError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .quotaExhausted:
            return "You're out of Voice Entries for now. Try typing this one instead."
        case .extractionFailed:
            return "Couldn't process your Voice Entry. Check your connection and try again."
        }
    }
}
