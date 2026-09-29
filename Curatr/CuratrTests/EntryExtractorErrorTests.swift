import Foundation
import Supabase
import XCTest
@testable import Curatr

final class EntryExtractorErrorTests: XCTestCase {
    func testClassifyReturnsQuotaExhaustedFor402() {
        let error = FunctionsError.httpError(code: 402, data: Data())
        XCTAssertEqual(EntryExtractorError.classify(error), .quotaExhausted)
    }

    func testClassifyReturnsExtractionFailedForOtherHTTPCodes() {
        XCTAssertEqual(EntryExtractorError.classify(FunctionsError.httpError(code: 401, data: Data())), .extractionFailed)
        XCTAssertEqual(EntryExtractorError.classify(FunctionsError.httpError(code: 502, data: Data())), .extractionFailed)
    }

    func testClassifyReturnsExtractionFailedForARelayError() {
        XCTAssertEqual(EntryExtractorError.classify(FunctionsError.relayError), .extractionFailed)
    }

    func testClassifyReturnsExtractionFailedForAnUnrelatedError() {
        struct StubError: Error {}
        XCTAssertEqual(EntryExtractorError.classify(StubError()), .extractionFailed)
    }

    func testEachCaseHasADistinctMessage() {
        XCTAssertNotEqual(
            EntryExtractorError.quotaExhausted.errorDescription,
            EntryExtractorError.extractionFailed.errorDescription
        )
    }
}
