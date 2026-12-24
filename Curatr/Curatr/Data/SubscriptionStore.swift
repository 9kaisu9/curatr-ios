import Foundation

/// The boundary between the paywall and the App Store (#92). The real conformance
/// (`StoreKitSubscriptionStore`) buys through StoreKit 2 with the Account's id as
/// `appAccountToken`, then posts what Apple signed to `record-subscription`, so the server, not the
/// device, decides what the Account is allowed. `FakeEntitlement` stands in for the Simulator's
/// fake-backed configuration and for tests.
protocol SubscriptionStore: Sendable {
    /// The subscription's products, monthly first.
    func offers() async throws -> [SubscriptionOffer]

    func purchase(_ offerID: SubscriptionOffer.ID, for accountID: AccountID) async throws -> PurchaseOutcome

    /// Asks the App Store for what this Apple ID already bought, and records it for `accountID`.
    func restorePurchases(for accountID: AccountID) async throws -> RestoreOutcome

    /// Records every transaction the App Store reports from now on — renewals, refunds, an Ask to
    /// Buy approved later — so the server hears about them while the app is open. Returns only
    /// when cancelled.
    func recordTransactionUpdates(for accountID: AccountID) async
}

struct SubscriptionOffer: Identifiable, Equatable, Sendable {
    enum Period: Equatable, Sendable {
        case month
        case year
    }

    /// The App Store product id.
    let id: String
    let displayName: String
    /// Localised by the App Store, currency and all.
    let displayPrice: String
    let period: Period
}

enum PurchaseOutcome: Equatable, Sendable {
    case subscribed
    /// Waiting on someone else — Ask to Buy, or a bank's own approval. The App Store reports it
    /// later, through `recordTransactionUpdates`.
    case pending
    case cancelled
}

enum RestoreOutcome: Equatable, Sendable {
    case restored
    case nothingToRestore
    /// Apple's sign-in was closed without answering.
    case cancelled
}
