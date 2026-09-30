import XCTest
@testable import Curatr

final class FakeTranscriberTests: XCTestCase {
    func testTranscribeRecordsTheAudioFileURLAndReturnsTheScriptedResult() async throws {
        let url = URL(fileURLWithPath: "/tmp/recording.m4a")
        let transcriber = FakeTranscriber(results: [.success("Great pasta at Padella")])

        let result = try await transcriber.transcribe(audioFileURL: url)

        XCTAssertEqual(result, "Great pasta at Padella")
        let received = await transcriber.receivedAudioFileURLs
        XCTAssertEqual(received, [url])
    }

    func testTranscribeThrowsAScriptedError() async {
        struct StubError: Error {}
        let transcriber = FakeTranscriber(results: [.failure(StubError())])

        do {
            _ = try await transcriber.transcribe(audioFileURL: URL(fileURLWithPath: "/tmp/a.m4a"))
            XCTFail("Expected transcribe to throw")
        } catch is StubError {
            // expected
        } catch {
            XCTFail("Expected StubError, got \(error)")
        }
    }

    func testTranscribeReturnsScriptedResultsInOrderAcrossCalls() async throws {
        let transcriber = FakeTranscriber(results: [.success("First"), .success("Second")])

        let first = try await transcriber.transcribe(audioFileURL: URL(fileURLWithPath: "/tmp/one.m4a"))
        let second = try await transcriber.transcribe(audioFileURL: URL(fileURLWithPath: "/tmp/two.m4a"))

        XCTAssertEqual(first, "First")
        XCTAssertEqual(second, "Second")
    }

    func testTranscribeThrowsWhenNoScriptedResultIsLeft() async {
        let transcriber = FakeTranscriber()

        do {
            _ = try await transcriber.transcribe(audioFileURL: URL(fileURLWithPath: "/tmp/a.m4a"))
            XCTFail("Expected transcribe to throw")
        } catch FakeTranscriberError.noScriptedResult {
            // expected
        } catch {
            XCTFail("Expected noScriptedResult, got \(error)")
        }
    }
}
