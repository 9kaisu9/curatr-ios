import Foundation

/// A fake App Store and Entitlement in one: no StoreKit, no backend. Buying here is what the real
/// server does on a verified purchase — the allowance turns monthly and the List limit lifts — so
/// the paywall can be walked end to end in the Simulator's fake-backed configuration.
actor FakeEntitlement: SubscriptionStore, VoiceEntryAllowanceStore, ListAllowanceStore {
    static let trialGrant = 20
    static let monthlyAllowance = 100
    static let listLimit = 5

    private var trialGrantRemaining: Int
    private var isSubscribed = false
    private let previouslySubscribed: Bool
    private let purchaseOutcome: PurchaseOutcome
    private let listLimit: Int
    /// How many Lists the Account owns: the fake `SchemaRepository`'s, which this can't see.
    private let ownedListCount: @Sendable () async -> Int

    init(
        isSubscribed: Bool = false,
        trialGrantRemaining: Int = FakeEntitlement.trialGrant,
        purchaseOutcome: PurchaseOutcome = .subscribed,
        previouslySubscribed: Bool = false,
        listLimit: Int = FakeEntitlement.listLimit,
        ownedListCount: @escaping @Sendable () async -> Int = { 0 }
    ) {
        self.isSubscribed = isSubscribed
        self.trialGrantRemaining = trialGrantRemaining
        self.purchaseOutcome = purchaseOutcome
        self.previouslySubscribed = previouslySubscribed
        self.listLimit = listLimit
        self.ownedListCount = ownedListCount
    }

    func offers() async throws -> [SubscriptionOffer] {
        [
            SubscriptionOffer(id: "io.curatr.Curatr.subscription.monthly", displayName: "Curatr Pro Monthly", displayPrice: "$4.99", period: .month),
            SubscriptionOffer(id: "io.curatr.Curatr.subscription.annual", displayName: "Curatr Pro Annual", displayPrice: "$49.99", period: .year),
        ]
    }

    func purchase(_ offerID: SubscriptionOffer.ID, for accountID: AccountID) async throws -> PurchaseOutcome {
        if purchaseOutcome == .subscribed {
            isSubscribed = true
        }
        return purchaseOutcome
    }

    func restorePurchases(for accountID: AccountID) async throws -> RestoreOutcome {
        guard previouslySubscribed else { return .nothingToRestore }
        isSubscribed = true
        return .restored
    }

    func recordTransactionUpdates(for accountID: AccountID) async {}

    func listAllowance() async throws -> ListAllowance {
        ListAllowance(limit: isSubscribed ? nil : listLimit, owned: await ownedListCount())
    }

    func allowance() async throws -> VoiceEntryAllowance {
        guard isSubscribed else {
            return VoiceEntryAllowance(
                kind: .trialGrant,
                allowance: Self.trialGrant,
                remaining: trialGrantRemaining,
                resetsAt: nil,
                monthlyAllowance: Self.monthlyAllowance
            )
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let monthStart = utc.dateInterval(of: .month, for: .now)!.start
        let resetsAt = utc.date(byAdding: .month, value: 1, to: monthStart)
        return VoiceEntryAllowance(
            kind: .monthly,
            allowance: Self.monthlyAllowance,
            remaining: Self.monthlyAllowance,
            resetsAt: resetsAt,
            monthlyAllowance: Self.monthlyAllowance
        )
    }
}
