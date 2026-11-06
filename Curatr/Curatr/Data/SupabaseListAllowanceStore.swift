import Foundation
import Supabase

/// The real `ListAllowanceStore`: `my_list_allowance`, which answers for the calling Account only.
actor SupabaseListAllowanceStore: ListAllowanceStore {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func listAllowance() async throws -> ListAllowance {
        let response = try await client.rpc("my_list_allowance").single().execute()
        return try ListAllowance.decode(fromRPC: response.data)
    }
}
