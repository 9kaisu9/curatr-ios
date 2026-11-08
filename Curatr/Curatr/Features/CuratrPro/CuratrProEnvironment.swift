import SwiftUI

/// Everything a screen needs to sell Curatr Pro or check what it buys: the App Store, and the
/// server's Voice Entry allowance and List limit for the signed-in Account. One value, set where
/// the signed-in app is built, so the paywall opens from Add Entry, Create List and the Profile
/// alike without each threading the stores through.
struct CuratrProAccess: Sendable {
    let accountID: AccountID
    let subscriptionStore: SubscriptionStore
    let voiceEntryAllowance: @Sendable () async throws -> VoiceEntryAllowance
    let listAllowance: @Sendable () async throws -> ListAllowance

    init(
        accountID: AccountID,
        subscriptionStore: SubscriptionStore,
        voiceEntryAllowanceStore: VoiceEntryAllowanceStore,
        listAllowanceStore: ListAllowanceStore
    ) {
        self.accountID = accountID
        self.subscriptionStore = subscriptionStore
        voiceEntryAllowance = { try await voiceEntryAllowanceStore.allowance() }
        listAllowance = { try await listAllowanceStore.listAllowance() }
    }

    func purchase(_ offerID: SubscriptionOffer.ID) async throws -> PurchaseOutcome {
        try await subscriptionStore.purchase(offerID, for: accountID)
    }

    func restorePurchases() async throws -> RestoreOutcome {
        try await subscriptionStore.restorePurchases(for: accountID)
    }

    /// What a preview sees: a fake App Store, with the Trial Grant whole and no Lists.
    static var none: CuratrProAccess {
        let entitlement = FakeEntitlement()
        return CuratrProAccess(
            accountID: AccountID(rawValue: UUID()),
            subscriptionStore: entitlement,
            voiceEntryAllowanceStore: entitlement,
            listAllowanceStore: entitlement
        )
    }
}

extension EnvironmentValues {
    /// Set once, where the signed-in app is built; the default is only ever seen by a preview.
    @Entry var curatrPro: CuratrProAccess = .none
}
