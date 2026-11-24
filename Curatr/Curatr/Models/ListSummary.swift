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

/// How the signed-in Account reaches a List: owning it, or Watching it with some Permission —
/// `invited`, a named grant's, or otherwise view through a Public List's Share Link.
enum ListAccess: Hashable, Sendable {
    case owner
    case watching(Permission, invited: Bool)

    var isOwner: Bool { self == .owner }

    /// Whether Entries may be added and changed — the owner's and an edit grant-holder's.
    var canEditEntries: Bool {
        if case .watching(.view, _) = self { false } else { true }
    }

    /// How a Watched List is given up while it still works, or nil for the Account's own.
    var departure: ListDeparture? {
        switch self {
        case .owner: nil
        case .watching(_, invited: true): .leave
        case .watching(_, invited: false): .stopWatching
        }
    }

    /// Whether Export to Spreadsheet and Import from Spreadsheet are offered (#250): the owner's
    /// alone. An edit grant-holder or a viewer exporting and importing again would make the
    /// independent copy Watch replaced (#14).
    var offersSpreadsheets: Bool { isOwner }

    /// What can be done to the List as a whole, from its card or its own screen: the owner's Edit,
    /// Share and Delete — all three theirs alone — or a Watcher's giving it up.
    var listActions: [ListAction] {
        if let departure { [.depart(departure)] } else { [.edit, .share, .delete] }
    }
}

/// One thing done to a List as a whole (`ListAccess.listActions`).
enum ListAction: Hashable, Sendable {
    case edit
    case share
    case delete
    case depart(ListDeparture)
}

/// Giving up a Watched List. Leaving one reached through a grant gives the grant up too, so coming
/// back takes a new invite; stopping Watching one reached through its Share Link can be undone by
/// Watching through the link again.
enum ListDeparture: Hashable, Sendable {
    case leave
    case stopWatching
}
