import Foundation

/// A fake App Store and allowance in one: no StoreKit, no backend. Buying here is what the real
/// server does on a verified purchase — the allowance turns monthly — so the paywall can be walked
/// end to end in the Simulator's fake-backed configuration.
actor FakeEntitlement: SubscriptionStore, VoiceEntryAllowanceStore {
    static let trialGrant = 20
    static let monthlyAllowance = 100

    private var trialGrantRemaining: Int
    private var isSubscribed = false
    private let previouslySubscribed: Bool
    private let purchaseOutcome: PurchaseOutcome

    init(
        trialGrantRemaining: Int = FakeEntitlement.trialGrant,
        purchaseOutcome: PurchaseOutcome = .subscribed,
        previouslySubscribed: Bool = false
    ) {
        self.trialGrantRemaining = trialGrantRemaining
        self.purchaseOutcome = purchaseOutcome
        self.previouslySubscribed = previouslySubscribed
    }

    func offers() async throws -> [SubscriptionOffer] {
        [
            SubscriptionOffer(id: "io.curatr.Curatr.voiceEntry.monthly", displayName: "Voice Entry Monthly", displayPrice: "$2.99", period: .month),
            SubscriptionOffer(id: "io.curatr.Curatr.voiceEntry.annual", displayName: "Voice Entry Annual", displayPrice: "$29.99", period: .year),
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
