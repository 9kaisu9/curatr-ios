import Foundation

/// A List as opening a grant-link or Share Link shows it, before anything is claimed or Watched:
/// what it is, what's in it, and the Permission claiming would give. Opening one leaves no record
/// and needs no sign-in (ADR-0004).
struct SharedListPreview: Equatable, Sendable {
    let listID: ListID
    let permission: Permission
    let details: ListDetails
    let schema: SchemaDraft
    let entries: [Entry]
}
