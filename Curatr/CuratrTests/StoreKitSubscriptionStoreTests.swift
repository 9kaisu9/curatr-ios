import XCTest
import Supabase
@testable import Curatr

/// Covers what `StoreKitSubscriptionStore` sends `record-subscription` and how it reads a refusal —
/// never StoreKit itself, which is exercised against `Curatr.storekit` in the Simulator (#92).
final class StoreKitSubscriptionStoreTests: XCTestCase {
    func testBodyCarriesBothSignedPayloadsInSnakeCase() throws {
        let body = RecordSubscriptionBody(signedTransaction: "tx.jws", signedRenewalInfo: "renewal.jws")

        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        )

        XCTAssertEqual(json["signed_transaction"] as? String, "tx.jws")
        XCTAssertEqual(json["signed_renewal_info"] as? String, "renewal.jws")
    }

    func testBodyLeavesOutRenewalInfoItDoesntHave() throws {
        let body = RecordSubscriptionBody(signedTransaction: "tx.jws", signedRenewalInfo: nil)

        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        )

        XCTAssertEqual(Set(json.keys), ["signed_transaction"])
    }

    /// The App Store subscription was bought while signed in to a different Curatr Account, so its
    /// `appAccountToken` names that one — the server won't move it, and retrying won't either.
    func testAnAccountMismatchIsItsOwnError() {
        let error = FunctionsError.httpError(code: 403, data: Data(#"{"error":"account_mismatch"}"#.utf8))

        XCTAssertEqual(SubscriptionStoreError.classify(error), .belongsToAnotherAccount)
    }

    func testAnyOtherRefusalIsAFailureToRecord() {
        XCTAssertEqual(SubscriptionStoreError.classify(FunctionsError.httpError(code: 400, data: Data())), .notRecorded)
        XCTAssertEqual(SubscriptionStoreError.classify(URLError(.notConnectedToInternet)), .notRecorded)
    }
}
