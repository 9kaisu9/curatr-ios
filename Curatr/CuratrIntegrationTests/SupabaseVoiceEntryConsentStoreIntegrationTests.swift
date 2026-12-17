import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Not part of the default fast unit-test run —
/// per #65's Testing Decision (which this ticket follows), exercise via the
/// `CuratrIntegrationTests` scheme, never `Curatr`'s.
final class SupabaseVoiceEntryConsentStoreIntegrationTests: XCTestCase {
    private var consentedAccountIDs: [UUID] = []

    override func tearDown() async throws {
        if !consentedAccountIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("voice_entry_consent")
                .delete()
                .in("account_id", values: consentedAccountIDs)
                .execute()
            consentedAccountIDs = []
        }
    }

    func testStatusIsNilForAnAccountThatHasNeverDecided() async throws {
        let store = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )

        let status = try await store.status(for: AccountID(rawValue: IntegrationTestSupport.ownerAccountID))

        XCTAssertNil(status)
    }

    func testRecordingAcceptedIsReadableBackAsAccepted() async throws {
        let accountID = IntegrationTestSupport.ownerAccountID
        consentedAccountIDs.append(accountID)
        let store = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )

        try await store.recordDecision(.accepted, for: AccountID(rawValue: accountID))
        let status = try await store.status(for: AccountID(rawValue: accountID))

        XCTAssertEqual(status, .accepted)
    }

    func testRecordingDeclinedIsReadableBackAsDeclined() async throws {
        let accountID = IntegrationTestSupport.otherAccountID
        consentedAccountIDs.append(accountID)
        let store = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )

        try await store.recordDecision(.declined, for: AccountID(rawValue: accountID))
        let status = try await store.status(for: AccountID(rawValue: accountID))

        XCTAssertEqual(status, .declined)
    }

    func testADecisionIsNeverAskedTwiceEvenFromASecondSessionForTheSameAccount() async throws {
        let accountID = IntegrationTestSupport.ownerAccountID
        consentedAccountIDs.append(accountID)
        let firstDeviceStore = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )
        try await firstDeviceStore.recordDecision(.accepted, for: AccountID(rawValue: accountID))

        // A distinct SupabaseClient (a second device's session), same Account.
        let secondDeviceStore = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )
        let status = try await secondDeviceStore.status(for: AccountID(rawValue: accountID))

        XCTAssertEqual(status, .accepted)
    }

    /// "Not Now" asks again on the next mic tap, so a yes must be able to follow a no — and consent
    /// must be withdrawable (#197).
    func testADecisionCanChangeEitherWay() async throws {
        let accountID = IntegrationTestSupport.otherAccountID
        consentedAccountIDs.append(accountID)
        let store = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )

        try await store.recordDecision(.declined, for: AccountID(rawValue: accountID))
        try await store.recordDecision(.accepted, for: AccountID(rawValue: accountID))
        let accepted = try await store.status(for: AccountID(rawValue: accountID))
        try await store.recordDecision(.declined, for: AccountID(rawValue: accountID))
        let withdrawn = try await store.status(for: AccountID(rawValue: accountID))

        XCTAssertEqual(accepted, .accepted)
        XCTAssertEqual(withdrawn, .declined)
    }

    /// #245: one consent covers Voice Entry and Describe a List; an acceptance of the older,
    /// Voice Entry-only wording doesn't cover List Proposals until accepted again.
    func testOnlyAnAcceptanceOfTheNewWordingCoversListProposals() async throws {
        let accountID = IntegrationTestSupport.ownerAccountID
        consentedAccountIDs.append(accountID)
        try await IntegrationTestSupport.serviceRoleClient
            .from("voice_entry_consent")
            .insert(["account_id": accountID.uuidString, "accepted": "true"])
            .execute()
        let store = SupabaseVoiceEntryConsentStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID)
        )

        let coversBefore = try await store.coversListProposals(for: AccountID(rawValue: accountID))
        XCTAssertFalse(coversBefore)

        try await store.recordDecision(.accepted, for: AccountID(rawValue: accountID))
        let coversAfter = try await store.coversListProposals(for: AccountID(rawValue: accountID))
        XCTAssertTrue(coversAfter)
    }
}
