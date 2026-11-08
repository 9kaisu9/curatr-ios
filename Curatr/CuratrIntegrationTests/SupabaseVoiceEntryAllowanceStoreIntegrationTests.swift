import XCTest
import Supabase
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Exercise via the `CuratrIntegrationTests`
/// scheme, never `Curatr`'s (#65).
final class SupabaseVoiceEntryAllowanceStoreIntegrationTests: XCTestCase {
    private let accountID = IntegrationTestSupport.otherAccountID

    override func tearDown() async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .from("app_store_subscription")
            .delete()
            .eq("account_id", value: accountID)
            .execute()
    }

    func testAnAccountWithoutASubscriptionReadsItsTrialGrant() async throws {
        let store = SupabaseVoiceEntryAllowanceStore(accountSession: IntegrationTestSupport.accountSession(for: accountID))

        let allowance = try await store.allowance()

        XCTAssertEqual(allowance.kind, .trialGrant)
        XCTAssertEqual(allowance.allowance, 20)
        XCTAssertNil(allowance.resetsAt)
    }

    func testASubscriberReadsThisMonthsAllowanceAndWhenItResets() async throws {
        // What `record-subscription` writes once Apple's signature and the token check out.
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("record_app_store_subscription", params: [
                "p_account_id": .string(accountID.uuidString),
                "p_original_transaction_id": .string("integration-\(UUID().uuidString)"),
                "p_product_id": .string("io.curatr.Curatr.subscription.monthly"),
                "p_environment": .string("Xcode"),
                "p_expires_at": .string(ISO8601DateFormatter().string(from: .now.addingTimeInterval(86_400))),
                "p_grace_period_expires_at": .null,
                "p_revoked_at": .null,
                "p_signed_at": .string(ISO8601DateFormatter().string(from: .now)),
            ] as [String: AnyJSON])
            .execute()
        let store = SupabaseVoiceEntryAllowanceStore(accountSession: IntegrationTestSupport.accountSession(for: accountID))

        let allowance = try await store.allowance()

        XCTAssertEqual(allowance.kind, .monthly)
        XCTAssertEqual(allowance.allowance, 100)
        XCTAssertNotNil(allowance.resetsAt)
    }
}
