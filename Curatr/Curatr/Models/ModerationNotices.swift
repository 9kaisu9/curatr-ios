import Foundation

/// What an operator has done to the signed-in Account, its Lists and its Profile, as far as it's
/// told: whether it's Quarantined, which of its Lists are held Private, and whether its Profile is
/// held — each with the Report's category, never anything else about the Report (CONTEXT.md,
/// Quarantine). And whether it has been removed, with the reason and when that becomes final
/// (CONTEXT.md, Account Removal).
struct ModerationNotices: Equatable, Sendable {
    var quarantine: ReportCategory?
    var heldLists: [ListID: ReportCategory]
    var profileHold: ReportCategory? = nil
    var removal: AccountRemoval? = nil

    static let none = ModerationNotices(quarantine: nil, heldLists: [:])

    /// Home's banner: a Removal, or else Quarantine — each reaches the whole Account. A removed
    /// Account is Quarantined too; the Removal is what it needs to know.
    var accountNotice: ModerationNotice? {
        if let removal { return .removal(removal) }
        return quarantine.map { .quarantine($0) }
    }

    /// The banner on one of the Account's own Lists. Quarantine covers every List, a hold just one;
    /// a List under both shows the Quarantine, the broader of the two.
    func notice(forOwnedList listID: ListID) -> ModerationNotice? {
        accountNotice ?? heldLists[listID].map { .listHeldPrivate($0) }
    }

    /// The banner on the Account's own Profile, where it's edited: Quarantine, which keeps it from
    /// being edited too, else a hold.
    var ownProfileNotice: ModerationNotice? {
        accountNotice ?? profileHold.map { .profileHeld($0) }
    }
}

/// An operator's Removal of the signed-in Account: why, and when it becomes final. Until then
/// Curatr alone can reverse it, so the banner says where to dispute it.
struct AccountRemoval: Equatable, Sendable {
    enum Reason: String, Codable, Sendable {
        case underMinimumAge = "under_minimum_age"
        case proscribedOrganisation = "proscribed_organisation"
    }

    let reason: Reason
    let endsAt: Date
}

/// One banner's worth of a moderation action: what happened, why, and where to ask about it.
enum ModerationNotice: Equatable, Sendable {
    case quarantine(ReportCategory)
    case listHeldPrivate(ReportCategory)
    case profileHeld(ReportCategory)
    case removal(AccountRemoval)

    /// Where to ask about it — the same address the Share Link page gives.
    static let contactEmail = "support@getcuratr.app"

    /// Every repository's answer to a Quarantined Account's write ('CT012'): what it can't do, and
    /// where to ask — never the Report itself (CONTEXT.md, Quarantine).
    static let quarantinedWriteMessage =
        "Your Account is in Quarantine, so it can't change anything right now. Questions? \(contactEmail)"

    /// Every repository's answer to a removed Account's write ('CT018').
    static let removedWriteMessage =
        "Your Account has been removed, so it can't change anything. Questions? \(contactEmail)"

    /// Every repository's answer to editing a held Profile ('CT015').
    static let profileHeldWriteMessage =
        "Your Profile can't be changed right now, after a Report. Questions? \(contactEmail)"

    var title: String {
        switch self {
        case .quarantine: "Your Account is in Quarantine"
        case .listHeldPrivate: "This List was made Private"
        case .profileHeld: "Your Profile was reset"
        case .removal: "Your Account has been removed"
        }
    }

    var message: String {
        switch self {
        case .quarantine(let category):
            "After a Report, your Account can still read its Lists, but can't add or change Entries, change Lists or share anything. \(Self.reason(category))"
        case .listHeldPrivate(let category):
            "After a Report, this List can't be made Public again for now. Everything else about it works as before. \(Self.reason(category))"
        case .profileHeld(let category):
            "After a Report, your Profile's name, bio and picture were removed, and it can't be changed for now. Your Lists work as before. \(Self.reason(category))"
        case .removal(let removal):
            "\(Self.reason(removal.reason)) Your Lists are Private and your Account can't change anything. On \(removal.endsAt.formatted(date: .long, time: .omitted)), your Account and every List it owns will be deleted. If this is a mistake, write to us before then."
        }
    }

    private static func reason(_ category: ReportCategory) -> String {
        "Report category: \(category.label)."
    }

    private static func reason(_ reason: AccountRemoval.Reason) -> String {
        switch reason {
        case .underMinimumAge:
            "Curatr is for people aged 16 or older, and we believe this Account belongs to someone younger."
        case .proscribedOrganisation:
            "After a Report, we believe this Account is run by a proscribed organisation."
        }
    }
}
