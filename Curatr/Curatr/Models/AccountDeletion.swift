import Foundation

/// What the app says about Account Deletion (CONTEXT.md; ADR-0007; #95): asked for from the
/// Account's own Profile, and permanent only once a 30-day grace period closes. Signing in again
/// before then cancels it — the backend's doing, on any sign-in (the `account_deletion` migration).
enum AccountDeletion {
    /// What the confirmation says before anything is asked of the backend.
    static let confirmationMessage = """
        You'll be signed out, and your Account will be deleted in 30 days. Every List you own goes \
        with it, including ones shared with other people. Sign in again before then to keep it.

        Your Voice Entry transcripts are deleted straight away. What you said or typed to describe a List was never kept.

        \(subscriptionReminder)
        """

    /// Curatr can't cancel an App Store subscription on the Account's behalf, so it has to say so.
    static let subscriptionReminder =
        "Deleting your Account doesn't cancel an App Store subscription. Cancel it in Settings, under your name, then Subscriptions."

    /// Every repository's answer to a write from an Account in its grace period ('CT016'). Only an
    /// out-of-date session on another device can make one: the device that asked signs out.
    static let inertWriteMessage =
        "Your Account is being deleted, so it can't change anything. Sign in again to keep it."

    /// What the sign-in screen says after the Account asked to be deleted.
    static func scheduledMessage(closesAt: Date) -> String {
        "Your Account will be deleted on \(closesAt.formatted(date: .long, time: .omitted)). Sign in before then to keep it."
    }
}
