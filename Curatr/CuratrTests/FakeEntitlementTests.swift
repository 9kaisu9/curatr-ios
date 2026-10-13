import XCTest
@testable import Curatr

final class FakeEntitlementTests: XCTestCase {
    private let accountID = AccountID(rawValue: UUID())

    func testAnAccountWithoutASubscriptionHoldsWhatsLeftOfItsTrialGrant() async throws {
        let entitlement = FakeEntitlement(trialGrantRemaining: 3)

        let allowance = try await entitlement.allowance()

        XCTAssertEqual(allowance.kind, .trialGrant)
        XCTAssertEqual(allowance.remaining, 3)
    }

    func testOffersTheMonthlyAndAnnualSubscription() async throws {
        let offers = try await FakeEntitlement().offers()

        XCTAssertEqual(offers.map(\.period), [.month, .year])
    }

    func testSubscribingUnlocksTheMonthlyAllowance() async throws {
        let entitlement = FakeEntitlement(trialGrantRemaining: 0)
        let offer = try await entitlement.offers()[0]

        let outcome = try await entitlement.purchase(offer.id, for: accountID)

        XCTAssertEqual(outcome, .subscribed)
        let allowance = try await entitlement.allowance()
        XCTAssertEqual(allowance.kind, .monthly)
        XCTAssertEqual(allowance.remaining, 100)
        XCTAssertNotNil(allowance.resetsAt)
    }

    func testABuyerWhoCancelsStaysOnTheTrialGrant() async throws {
        let entitlement = FakeEntitlement(trialGrantRemaining: 0, purchaseOutcome: .cancelled)
        let offer = try await entitlement.offers()[0]

        let outcome = try await entitlement.purchase(offer.id, for: accountID)

        XCTAssertEqual(outcome, .cancelled)
        let allowance = try await entitlement.allowance()
        XCTAssertEqual(allowance.kind, .trialGrant)
    }

    func testRestoringFindsASubscriptionBoughtBefore() async throws {
        let entitlement = FakeEntitlement(trialGrantRemaining: 0, previouslySubscribed: true)

        let outcome = try await entitlement.restorePurchases(for: accountID)

        XCTAssertEqual(outcome, .restored)
        let allowance = try await entitlement.allowance()
        XCTAssertEqual(allowance.kind, .monthly)
    }

    func testRestoringWithNothingBoughtSaysSo() async throws {
        let entitlement = FakeEntitlement(trialGrantRemaining: 0)

        let outcome = try await entitlement.restorePurchases(for: accountID)

        XCTAssertEqual(outcome, .nothingToRestore)
        let allowance = try await entitlement.allowance()
        XCTAssertEqual(allowance.kind, .trialGrant)
    }
}
