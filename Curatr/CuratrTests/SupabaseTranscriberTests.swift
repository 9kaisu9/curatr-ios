import XCTest
@testable import Curatr

/// Covers `TranscribeRequestBody`/`TranscribeResponse`'s pure encode/decode only — never the Edge
/// Function call itself, which needs a real deployed function and a real AssemblyAI call to
/// exercise, mirroring `SupabaseEntryExtractorTests`'s own boundary.
final class SupabaseTranscriberTests: XCTestCase {
    func testRequestBodyEncodesSnakeCaseKeysMatchingTheEdgeFunctionsContract() throws {
        let body = TranscribeRequestBody(audioBase64: "YWJj", mimeType: "audio/mp4")

        let data = try JSONEncoder().encode(body)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: String]

        XCTAssertEqual(json?["audio_base64"], "YWJj")
        XCTAssertEqual(json?["mime_type"], "audio/mp4")
    }

    func testResponseDecodesTheTranscriptField() throws {
        let data = Data(#"{"transcript": "A cozy Italian place."}"#.utf8)

        let response = try JSONDecoder().decode(TranscribeResponse.self, from: data)

        XCTAssertEqual(response.transcript, "A cozy Italian place.")
    }
}
