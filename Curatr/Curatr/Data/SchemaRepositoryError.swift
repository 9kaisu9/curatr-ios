import Foundation
import Supabase

/// What the create-List and edit-List flows show when a `SchemaRepository` call fails. Both flows
/// render `error.localizedDescription` verbatim in their alerts, which is what the `LocalizedError`
/// conformance below is for.
///
/// Deliberately coarser than `EntryRepositoryError`: there is no Schema-side counterpart to the
/// Entry cap's "must not disclose the owner's plan/usage" rule (ADR-0005), so the split here is
/// only ever between "that List isn't there" and "the call didn't work".
enum SchemaRepositoryError: Error, Equatable, Sendable {
    /// Asked for a List id there is no List for — or one belonging to another Account, which the
    /// backend deliberately answers identically (see the `schema_rpcs` migration on 'CT002'), so a
    /// probe learns nothing from the difference.
    case listNotFound
    /// A create or save didn't land: a dropped connection, a 5xx, a rejected write.
    case saveFailed
    /// A load didn't come back, or came back in a shape this app can't read.
    case loadFailed

    /// `load_schema`/`save_schema`'s "no such List for you" arrives as a `PostgrestError` carrying
    /// the SQLSTATE their migration reserves for it. Everything else — a dropped connection, a
    /// 5xx, a decoding failure, the 'CT003'/'CT004' client-bug rejections an owner can neither
    /// cause nor act on, and 'CT009' (regenerating a Private List's Share Link, which the edit flow
    /// never offers) — is whichever generic failure the caller was in the middle of.
    static func classify(_ error: Error, otherwise fallback: SchemaRepositoryError) -> SchemaRepositoryError {
        if let postgrestError = error as? PostgrestError, postgrestError.code == "CT002" {
            return .listNotFound
        }
        return fallback
    }
}

extension SchemaRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .listNotFound:
            return "That List no longer exists."
        case .saveFailed:
            return "Couldn't save this List. Check your connection and try again."
        case .loadFailed:
            return "Couldn't load this List. Check your connection and try again."
        }
    }
}
