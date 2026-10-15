import Foundation
import Supabase

/// The real `Transcriber`: calls the deployed `transcribe-audio` Edge Function with the recorded
/// audio, base64-encoded into a JSON body — the same convention `SupabaseEntryExtractor` uses for
/// its own request, rather than reaching for a binary/multipart invoke path supabase-swift doesn't
/// offer a typed shortcut for. Requires an `AccountSession` to construct, exactly like
/// `SupabaseEntryExtractor`.
actor SupabaseTranscriber: Transcriber {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func transcribe(audioFileURL: URL) async throws -> String {
        let audioData = try Data(contentsOf: audioFileURL)
        let body = TranscribeRequestBody(audioBase64: audioData.base64EncodedString(), mimeType: "audio/mp4")
        do {
            let response: TranscribeResponse = try await client.functions.invoke(
                "transcribe-audio",
                options: FunctionInvokeOptions(body: body)
            )
            return response.transcript
        } catch {
            throw TranscriberError.classify(error)
        }
    }
}

// MARK: - Request/response

/// `transcribe-audio`'s request body, matching
/// `supabase/functions/transcribe-audio/request.ts`'s `{audio_base64, mime_type}` contract verbatim.
struct TranscribeRequestBody: Encodable, Sendable {
    let audioBase64: String
    let mimeType: String

    enum CodingKeys: String, CodingKey {
        case audioBase64 = "audio_base64"
        case mimeType = "mime_type"
    }
}

/// `transcribe-audio`'s success response: `{transcript}`.
struct TranscribeResponse: Decodable, Sendable {
    let transcript: String
}
