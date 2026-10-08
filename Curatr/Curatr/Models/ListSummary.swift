import Foundation

/// One List as home and the List browser show it: which List, its identity (ADR-0008) and how the
/// signed-in Account reaches it — never its Schema, which the browser has no use for and which only
/// `SchemaRepository.load` assembles.
struct ListSummary: Identifiable, Hashable, Sendable {
    let id: ListID
    var details: ListDetails
    var access: ListAccess = .owner
    /// Whose List it is, for one the Account Watches — what leads to that owner's Profile. nil for
    /// the Account's own.
    var owner: ProfileSummary?
}

/// How the signed-in Account reaches a List: owning it, or Watching it with some Permission — a
/// named grant's, or view through a Public List's Share Link.
enum ListAccess: Hashable, Sendable {
    case owner
    case watching(Permission)

    var isOwner: Bool { self == .owner }

    /// Whether Entries may be added and changed — the owner's and an edit grant-holder's.
    var canEditEntries: Bool { self != .watching(.view) }
}
