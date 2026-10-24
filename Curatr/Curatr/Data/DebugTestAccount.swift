import Foundation

#if DEBUG
/// The test Accounts `supabase/seed.sql` and `supabase/test_accounts.sql` create, locally and on
/// the deployed project, for `SignInView`'s DEBUG-only picker. Never compiled into Release.
struct DebugTestAccount: Identifiable {
    let email: String
    /// What the Account is for, in the picker.
    let purpose: String

    var id: String { email }

    /// seed.sql's local-dev password, shared by every test Account.
    static let password = SeededEntryFixtures.ownerPassword

    static let all = [
        DebugTestAccount(email: SeededEntryFixtures.ownerEmail, purpose: "Owner: owns Restaurants"),
        DebugTestAccount(email: "other@example.com", purpose: "Other: can edit Owner's Restaurants"),
        DebugTestAccount(email: "trial-spent@example.com", purpose: "Trial Grant spent: paywall"),
        DebugTestAccount(email: "subscriber@example.com", purpose: "Subscribed: 97 of 100 left"),
        DebugTestAccount(email: "subscriber-spent@example.com", purpose: "Subscribed: this month spent"),
        DebugTestAccount(email: "new@example.com", purpose: "New: no Lists, first run"),
    ]
}
#endif
