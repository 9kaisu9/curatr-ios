import XCTest
@testable import Curatr

final class FakeEntryExtractorTests: XCTestCase {
    func testExtractRecordsTheTranscriptAndSchemaAndReturnsTheScriptedResult() async throws {
        var expected = EntryDraft()
        expected.setProposedName("Padella")
        let schema = SchemaDraft()
        let extractor = FakeEntryExtractor(results: [.success(expected)])

        let result = try await extractor.extract(transcript: "Great pasta at Padella", schema: schema)

        XCTAssertEqual(result, expected)
        let received = await extractor.receivedTranscripts
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received[0].transcript, "Great pasta at Padella")
        XCTAssertEqual(received[0].schema, schema)
    }

    func testExtractThrowsAScriptedError() async {
        struct StubError: Error {}
        let extractor = FakeEntryExtractor(results: [.failure(StubError())])

        do {
            _ = try await extractor.extract(transcript: "anything", schema: SchemaDraft())
            XCTFail("Expected extract to throw")
        } catch is StubError {
            // expected
        } catch {
            XCTFail("Expected StubError, got \(error)")
        }
    }

    func testExtractReturnsScriptedResultsInOrderAcrossCalls() async throws {
        var first = EntryDraft()
        first.setProposedName("First")
        var second = EntryDraft()
        second.setProposedName("Second")
        let extractor = FakeEntryExtractor(results: [.success(first), .success(second)])

        let firstResult = try await extractor.extract(transcript: "one", schema: SchemaDraft())
        let secondResult = try await extractor.extract(transcript: "two", schema: SchemaDraft())

        XCTAssertEqual(firstResult, first)
        XCTAssertEqual(secondResult, second)
    }

    func testExtractThrowsWhenNoScriptedResultIsLeft() async throws {
        let extractor = FakeEntryExtractor()

        do {
            _ = try await extractor.extract(transcript: "anything", schema: SchemaDraft())
            XCTFail("Expected extract to throw")
        } catch FakeEntryExtractorError.noScriptedResult {
            // expected
        }
    }

    func testExtractCanReturnAnEntryDraftWithFieldsLeftNilMimickingUnmentionedSpeech() async throws {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: .text)
        var proposed = EntryDraft(schema: schema)
        proposed.setProposedName("Padella")
        // The Field was never mentioned, so extraction leaves it unset.
        let extractor = FakeEntryExtractor(results: [.success(proposed)])

        let result = try await extractor.extract(transcript: "Great meal", schema: schema)

        XCTAssertNil(result.fieldValue(for: fieldID)?.value)
    }
}
