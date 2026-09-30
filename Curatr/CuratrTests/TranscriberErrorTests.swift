import Foundation
import Supabase
import XCTest
@testable import Curatr

final class TranscriberErrorTests: XCTestCase {
    func testClassifyReturnsQuotaExhaustedFor402() {
        let error = FunctionsError.httpError(code: 402, data: Data())
        XCTAssertEqual(TranscriberError.classify(error), .quotaExhausted)
    }

    func testClassifyReturnsTranscriptionFailedForOtherHTTPCodes() {
        XCTAssertEqual(TranscriberError.classify(FunctionsError.httpError(code: 401, data: Data())), .transcriptionFailed)
        XCTAssertEqual(TranscriberError.classify(FunctionsError.httpError(code: 502, data: Data())), .transcriptionFailed)
    }

    func testClassifyReturnsTranscriptionFailedForARelayError() {
        XCTAssertEqual(TranscriberError.classify(FunctionsError.relayError), .transcriptionFailed)
    }

    func testClassifyReturnsNetworkUnavailableForAConnectivityURLError() {
        let cases: [URLError.Code] = [
            .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dataNotAllowed,
        ]
        for code in cases {
            XCTAssertEqual(TranscriberError.classify(URLError(code)), .networkUnavailable, "code: \(code)")
        }
    }

    func testClassifyReturnsTranscriptionFailedForANonConnectivityURLError() {
        XCTAssertEqual(TranscriberError.classify(URLError(.badServerResponse)), .transcriptionFailed)
    }

    func testClassifyReturnsTranscriptionFailedForAnUnrelatedError() {
        struct StubError: Error {}
        XCTAssertEqual(TranscriberError.classify(StubError()), .transcriptionFailed)
    }

    func testEachCaseHasADistinctMessage() {
        let messages = Set([
            TranscriberError.quotaExhausted.errorDescription,
            TranscriberError.networkUnavailable.errorDescription,
            TranscriberError.transcriptionFailed.errorDescription,
        ])
        XCTAssertEqual(messages.count, 3)
    }
}
