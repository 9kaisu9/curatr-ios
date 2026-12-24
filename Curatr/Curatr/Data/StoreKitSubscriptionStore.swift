import Foundation
import StoreKit
import Supabase

/// The real `SubscriptionStore`: StoreKit 2 against the App Store — or, run from the
/// `Curatr Real Backend` scheme, against `Curatr.storekit`, which needs no paid Apple team.
///
/// Every purchase carries the Account's id as its `appAccountToken`, and every transaction StoreKit
/// hands over is posted, as Apple signed it, to `record-subscription`, which checks the signature
/// and the token before the Account is allowed anything (#7). The device's own verification is only
/// a first filter: nothing unverified is posted, but nothing verified here is believed either.
actor StoreKitSubscriptionStore: SubscriptionStore {
    static let productIDs = ["io.curatr.Curatr.subscription.monthly", "io.curatr.Curatr.subscription.annual"]

    private let client: SupabaseClient
    private var productsByID: [String: Product] = [:]

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    /// Throws `.unavailable` rather than returning nothing when the App Store has none of the
    /// products — as on any build StoreKit isn't serving `Curatr.storekit` to until they exist in
    /// App Store Connect — so the paywall says so instead of showing no way to subscribe.
    func offers() async throws -> [SubscriptionOffer] {
        let products: [Product]
        do {
            products = try await Product.products(for: Self.productIDs)
        } catch {
            throw SubscriptionStoreError.unavailable
        }
        guard !products.isEmpty else { throw SubscriptionStoreError.unavailable }
        productsByID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
        return products
            .compactMap { product -> SubscriptionOffer? in
                guard let period = product.subscription?.subscriptionPeriod else { return nil }
                return SubscriptionOffer(
                    id: product.id,
                    displayName: product.displayName,
                    displayPrice: product.displayPrice,
                    period: period.unit == .year ? .year : .month
                )
            }
            .sorted { $0.period == .month && $1.period == .year }
    }

    func purchase(_ offerID: SubscriptionOffer.ID, for accountID: AccountID) async throws -> PurchaseOutcome {
        var product = productsByID[offerID]
        if product == nil {
            product = try? await Product.products(for: [offerID]).first
        }
        guard let product else { throw SubscriptionStoreError.unavailable }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase(options: [.appAccountToken(accountID.rawValue)])
        } catch {
            guard let failure = SubscriptionStoreError.classify(appStore: error) else { return .cancelled }
            throw failure
        }
        switch result {
        case .success(let verification):
            try await record(verification)
            return .subscribed
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    func restorePurchases(for accountID: AccountID) async throws -> RestoreOutcome {
        do {
            try await AppStore.sync()
        } catch {
            guard let failure = SubscriptionStoreError.classify(appStore: error) else { return .cancelled }
            throw failure
        }
        var restored = false
        // Includes a subscription in Apple's billing grace period, which still buys Voice Entries.
        // One the device can't verify is skipped rather than failing the rest.
        for await verification in Transaction.currentEntitlements where Self.isSubscription(verification) {
            guard case .verified = verification else { continue }
            try await record(verification)
            restored = true
        }
        return restored ? .restored : .nothingToRestore
    }

    func recordTransactionUpdates(for accountID: AccountID) async {
        // What changed while the app was closed first — a renewal, most often — then whatever the
        // App Store reports from here on. A failure is dropped: StoreKit reports an unfinished
        // transaction again next launch, and the paywall's Restore Purchases is always there.
        for await verification in Transaction.currentEntitlements where Self.isSubscription(verification) {
            try? await record(verification)
        }
        for await verification in Transaction.updates where Self.isSubscription(verification) {
            try? await record(verification)
        }
    }

    private static func isSubscription(_ verification: VerificationResult<Transaction>) -> Bool {
        productIDs.contains(verification.unsafePayloadValue.productID)
    }

    /// Posts what Apple signed, then finishes the transaction once the server has answered for
    /// good — recorded, or refused in a way a retry can't change.
    private func record(_ verification: VerificationResult<Transaction>) async throws {
        guard case .verified(let transaction) = verification else {
            throw SubscriptionStoreError.notRecorded
        }
        let renewalInfo = await transaction.subscriptionStatus?.renewalInfo.jwsRepresentation
        do {
            try await client.functions.invoke(
                "record-subscription",
                options: FunctionInvokeOptions(
                    body: RecordSubscriptionBody(
                        signedTransaction: verification.jwsRepresentation,
                        signedRenewalInfo: renewalInfo
                    )
                )
            )
        } catch {
            if case let FunctionsError.httpError(code, _) = error, (400..<500).contains(code), code != 401 {
                await transaction.finish()
            }
            throw SubscriptionStoreError.classify(error)
        }
        await transaction.finish()
    }
}

/// `record-subscription`'s request body, matching `supabase/functions/record-subscription/handler.ts`.
struct RecordSubscriptionBody: Encodable, Equatable {
    let signedTransaction: String
    let signedRenewalInfo: String?

    enum CodingKeys: String, CodingKey {
        case signedTransaction = "signed_transaction"
        case signedRenewalInfo = "signed_renewal_info"
    }
}

enum SubscriptionStoreError: Equatable, Sendable {
    /// The App Store has no subscription to offer, or couldn't be reached to ask.
    case unavailable
    /// This device doesn't allow purchases, as Screen Time can set.
    case notAllowed
    /// The subscription was bought while signed in to a different Curatr Account: its
    /// `appAccountToken` names that one.
    case belongsToAnotherAccount
    /// Bought, but the server hasn't recorded it — so it doesn't count yet.
    case notRecorded

    /// What the App Store itself threw, in Curatr's words — or nil when it was only the person
    /// closing Apple's own sign-in or payment sheet, which is no error.
    static func classify(appStore error: Error) -> SubscriptionStoreError? {
        if case StoreKitError.userCancelled = error { return nil }
        if case Product.PurchaseError.purchaseNotAllowed = error { return .notAllowed }
        return .unavailable
    }

    /// `record-subscription` answers a token for another Account with a 403; anything else it or
    /// the network does is `.notRecorded`.
    static func classify(_ error: Error) -> SubscriptionStoreError {
        if case let FunctionsError.httpError(code, _) = error, code == 403 {
            return .belongsToAnotherAccount
        }
        return .notRecorded
    }
}

extension SubscriptionStoreError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Subscriptions aren't available right now. Check your connection and try again later."
        case .notAllowed:
            return "Purchases are turned off on this device. Allow them in Settings, under Screen Time."
        case .belongsToAnotherAccount:
            return "This Apple ID's subscription belongs to a different Curatr account. Sign in to that account to use it."
        case .notRecorded:
            return "The App Store has your subscription, but Curatr couldn't confirm it yet. Try Restore Purchases in a moment."
        }
    }
}
