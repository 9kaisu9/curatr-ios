import Foundation
import Supabase

/// What the Entry screens show when an `EntryRepository` call fails — kept distinct from a
/// generic network/server failure per #65's acceptance criteria: hitting the Entry cap must never
/// disclose the List owner's plan/usage (ADR-0005), so it gets its own generic message, while every
/// other failure leaves the form intact with a message that says nothing Entry-cap-specific.
enum EntryRepositoryError: Equatable, Sendable {
    case entryCapReached
    /// The Entry being edited or deleted isn't there for this Account: never existed, already
    /// deleted, or in a List it can't edit — deliberately one answer, as `CT002` is for Lists.
    case entryNotFound
    case saveFailed
    case loadFailed
    case deleteFailed

    /// `save_entry`'s cap rejection surfaces through PostgREST as a `PostgrestError` carrying
    /// Postgres's own SQLSTATE for it, per `check_entry_cap()`'s doc comment: 'CT001';
    /// `update_entry`/`delete_entry`'s "no such Entry for you" is 'CT005'. Anything else — a
    /// dropped connection, a 5xx, a decoding failure — is whichever generic failure the caller was
    /// in the middle of.
    static func classify(_ error: Error, otherwise fallback: EntryRepositoryError) -> EntryRepositoryError {
        if let postgrestError = error as? PostgrestError {
            switch postgrestError.code {
            case "CT001": return .entryCapReached
            case "CT005": return .entryNotFound
            default: break
            }
        }
        return fallback
    }
}

extension EntryRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .entryCapReached:
            return "This List is full."
        case .entryNotFound:
            return "This Entry no longer exists."
        case .saveFailed:
            return "Couldn't save this Entry. Check your connection and try again."
        case .loadFailed:
            return "Couldn't load these Entries. Check your connection and try again."
        case .deleteFailed:
            return "Couldn't delete this Entry. Check your connection and try again."
        }
    }
}
