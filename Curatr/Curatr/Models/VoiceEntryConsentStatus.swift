import Foundation

/// Whether an Account has decided about Voice Entry's one-time consent prompt (#66), persisted
/// server-side against the Account — per Apple Guideline 5.1.2(i) (#18 item 6) — so a decision
/// follows across every device and is never asked twice. `nil` (no persisted row) means the
/// Account has never decided, not that it declined.
enum VoiceEntryConsentStatus: Sendable, Equatable {
    case accepted
    case declined
}
