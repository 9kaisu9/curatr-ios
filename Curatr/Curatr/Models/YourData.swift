import Foundation

/// What the Account's own Profile offers under "Your Data" (#194; Children's code standard 15):
/// its rights, each one tap away. A copy of its data and a complaint about how it's used both go to
/// support by email — a well-signposted request route, not a self-serve export. A complaint is
/// acknowledged within 30 days (DPA 2018 s.164A).
enum YourData {
    static let privacyPolicyURL = URL(string: "https://getcuratr.app/privacy")!

    /// An email to support asking for a copy of the Account's data, its Handle filled in so it can
    /// be found.
    static func copyRequest(handle: String?) -> URL {
        mail(
            subject: "Request a copy of my data",
            body: "Please send me a copy of the personal data Curatr holds about my Account\(account(handle)).\n\n"
        )
    }

    /// An email to support complaining about how the Account's data is used.
    static func complaint(handle: String?) -> URL {
        mail(
            subject: "Complaint about how Curatr uses my data",
            body: "My Account\(account(handle)).\n\nWhat happened:\n\n"
        )
    }

    private static func account(_ handle: String?) -> String {
        handle.map { ": @\($0)" } ?? ""
    }

    private static func mail(subject: String, body: String) -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = ModerationNotice.contactEmail
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url!
    }
}

/// The signed-in Account's Voice Entry decision, as its own Profile reads and withdraws it.
struct VoiceEntryConsentAccess: Sendable {
    let status: @Sendable () async throws -> VoiceEntryConsentStatus?
    let withdraw: @Sendable () async throws -> Void

    init(store: VoiceEntryConsentStore, accountID: AccountID) {
        status = { try await store.status(for: accountID) }
        withdraw = { try await store.recordDecision(.declined, for: accountID) }
    }

    /// What a preview sees: never decided, and nothing to withdraw.
    static let none = VoiceEntryConsentAccess(store: FakeVoiceEntryConsentStore(), accountID: AccountID(rawValue: UUID()))
}
