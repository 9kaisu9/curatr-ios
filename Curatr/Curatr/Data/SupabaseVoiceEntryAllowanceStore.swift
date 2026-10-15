import Foundation
import Supabase

/// The real `VoiceEntryAllowanceStore`: `my_voice_entry_allowance`, which answers for the calling
/// Account only. Requires an `AccountSession` to construct, like `SupabaseVoiceEntryConsentStore`.
actor SupabaseVoiceEntryAllowanceStore: VoiceEntryAllowanceStore {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func allowance() async throws -> VoiceEntryAllowance {
        let response = try await client.rpc("my_voice_entry_allowance").single().execute()
        return try VoiceEntryAllowance.decode(fromRPC: response.data)
    }
}
