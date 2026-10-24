import Foundation

/// What an operator has done to the signed-in Account, its Lists and its Profile, as far as it's
/// told: whether it's Quarantined, which of its Lists are held Private, and whether its Profile is
/// held — each with the Report's category, never anything else about the Report (CONTEXT.md,
/// Quarantine).
struct ModerationNotices: Equatable, Sendable {
    var quarantine: ReportCategory?
    var heldLists: [ListID: ReportCategory]
    var profileHold: ReportCategory? = nil

    static let none = ModerationNotices(quarantine: nil, heldLists: [:])

    /// Home's banner: Quarantine, which reaches the whole Account.
    var accountNotice: ModerationNotice? {
        quarantine.map { ModerationNotice(kind: .quarantine, category: $0) }
    }

    /// The banner on one of the Account's own Lists. Quarantine covers every List, a hold just one;
    /// a List under both shows the Quarantine, the broader of the two.
    func notice(forOwnedList listID: ListID) -> ModerationNotice? {
        accountNotice ?? heldLists[listID].map { ModerationNotice(kind: .listHeldPrivate, category: $0) }
    }

    /// The banner on the Account's own Profile, where it's edited: Quarantine, which keeps it from
    /// being edited too, else a hold.
    var ownProfileNotice: ModerationNotice? {
        accountNotice ?? profileHold.map { ModerationNotice(kind: .profileHeld, category: $0) }
    }
}

/// One banner's worth of a moderation action: what happened, the Report's category, and where to
/// ask about it.
struct ModerationNotice: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case quarantine
        case listHeldPrivate
        case profileHeld
    }

    let kind: Kind
    let category: ReportCategory

    /// Where to ask about it — the same address the Share Link page gives.
    static let contactEmail = "support@getcuratr.app"

    /// Every repository's answer to a Quarantined Account's write ('CT012'): what it can't do, and
    /// where to ask — never the Report itself (CONTEXT.md, Quarantine).
    static let quarantinedWriteMessage =
        "Your Account is in Quarantine, so it can't change anything right now. Questions? \(contactEmail)"

    /// Every repository's answer to editing a held Profile ('CT015').
    static let profileHeldWriteMessage =
        "Your Profile can't be changed right now, after a Report. Questions? \(contactEmail)"

    var title: String {
        switch kind {
        case .quarantine: "Your Account is in Quarantine"
        case .listHeldPrivate: "This List was made Private"
        case .profileHeld: "Your Profile was reset"
        }
    }

    var message: String {
        let reason = "Report category: \(category.label)."
        return switch kind {
        case .quarantine:
            "After a Report, your Account can still read its Lists, but can't add or change Entries, change Lists or share anything. \(reason)"
        case .listHeldPrivate:
            "After a Report, this List can't be made Public again for now. Everything else about it works as before. \(reason)"
        case .profileHeld:
            "After a Report, your Profile's name, bio and picture were removed, and it can't be changed for now. Your Lists work as before. \(reason)"
        }
    }
}
