import Foundation
import Supabase

/// What `AddEntryView` shows when `SupabaseEntryRepository.save` fails — kept distinct from a
/// generic network/server failure per #65's acceptance criteria: hitting the Entry cap must never
/// disclose the List owner's plan/usage (ADR-0005), so it gets its own generic message, while every
/// other failure leaves the form intact with a message that says nothing Entry-cap-specific.
enum EntryRepositoryError: Equatable, Sendable {
    case entryCapReached
    case saveFailed

    /// `save_entry`'s cap rejection surfaces through PostgREST as a `PostgrestError` carrying
    /// Postgres's own SQLSTATE for it, per `check_entry_cap()`'s doc comment: 'CT001'. Anything
    /// else — a dropped connection, a 5xx, a decoding failure — is a plain `.saveFailed`.
    static func classify(_ error: Error) -> EntryRepositoryError {
        if let postgrestError = error as? PostgrestError, postgrestError.code == "CT001" {
            return .entryCapReached
        }
        return .saveFailed
    }
}

extension EntryRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .entryCapReached:
            return "This List is full."
        case .saveFailed:
            return "Couldn't save this Entry. Check your connection and try again."
        }
    }
}
