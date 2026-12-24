import Foundation
import StoreKit
import XCTest
@testable import Curatr

/// What a real failure says, on the paths the fakes never fail on: Curatr's own words, never the
/// App Store's or the database's.
final class BackendFailureMessageTests: XCTestCase {
    func testClosingAppleSignInDuringARestoreIsNoError() {
        XCTAssertNil(SubscriptionStoreError.classify(appStore: StoreKitError.userCancelled))
    }

    func testAnAppStoreFailureReadsAsSubscriptionsBeingUnavailable() {
        XCTAssertEqual(SubscriptionStoreError.classify(appStore: StoreKitError.unknown), .unavailable)
        XCTAssertEqual(
            SubscriptionStoreError.classify(appStore: StoreKitError.networkError(URLError(.notConnectedToInternet))),
            .unavailable
        )
        XCTAssertEqual(SubscriptionStoreError.classify(appStore: Product.PurchaseError.productUnavailable), .unavailable)
    }

    func testWhatCuratrAlreadyKnowsWentWrongIsKept() {
        XCTAssertEqual(SubscriptionStoreError.classify(appStore: SubscriptionStoreError.notRecorded), .notRecorded)
        XCTAssertEqual(
            SubscriptionStoreError.classify(appStore: SubscriptionStoreError.belongsToAnotherAccount),
            .belongsToAnotherAccount
        )
    }

    func testAConsentDecisionThatDoesntSaveSaysSoInCuratrsWords() async {
        let accountID = AccountID(rawValue: UUID())
        let store = SupabaseVoiceEntryConsentStore(accountSession: AccountSession(accountID: accountID) {
            throw URLError(.notConnectedToInternet)
        })

        do {
            try await store.recordDecision(.accepted, for: accountID)
            XCTFail("Expected recordDecision to throw")
        } catch {
            XCTAssertEqual(error as? VoiceEntryConsentError, .notSaved)
        }
    }
}
