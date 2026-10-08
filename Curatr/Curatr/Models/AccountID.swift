import Foundation

/// Identifies the Account behind a signed-in `AccountSession` — Supabase Auth's `auth.users.id`.
/// Unlike `EntryID`/`ListID`, there's no default: an Account id always comes from a real sign-in,
/// never client-minted.
struct AccountID: Hashable, Sendable, Codable {
    let rawValue: UUID
}
