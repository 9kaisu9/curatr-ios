import Foundation

/// Who else reaches one of the owner's Lists, as only its owner sees it (ADR-0004): every named
/// grant, view apart from edit, and every Account Watching through the current Share Link, by
/// identity rather than a count.
struct Membership: Hashable, Sendable {
    var grants: [Grant] = []
    var watchers: [Watcher] = []

    struct Grant: Identifiable, Hashable, Sendable {
        let accountID: AccountID
        /// Display name, else email, until Profiles and Handles (#91) give an Account a public one.
        let name: String
        let permission: Permission

        var id: AccountID { accountID }
    }

    /// No way to remove one: a Public List's Share Link is open and permanent, so cutting off one
    /// Watcher can't stop them reopening it. Regenerating the link is the only lever (ADR-0004).
    struct Watcher: Identifiable, Hashable, Sendable {
        let accountID: AccountID
        let name: String

        var id: AccountID { accountID }
    }
}
