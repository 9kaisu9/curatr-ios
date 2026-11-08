import XCTest
import Supabase
@testable import Curatr

/// The List limit (#249) end to end: what `my_list_allowance` tells the app, and the server refusing
/// a List over the limit as `SchemaRepositoryError.listLimitReached`. Runs against a real local
/// Supabase project, as every `CuratrIntegrationTests` file does (#65).
final class SupabaseListAllowanceStoreIntegrationTests: XCTestCase {
    private let accountID = IntegrationTestSupport.otherAccountID
    private var createdListIDs: [ListID] = []

    override func tearDown() async throws {
        for listID in createdListIDs {
            try await IntegrationTestSupport.serviceRoleClient
                .from("list")
                .delete()
                .eq("id", value: listID.rawValue)
                .execute()
        }
        try await IntegrationTestSupport.serviceRoleClient
            .from("app_store_subscription")
            .delete()
            .eq("account_id", value: accountID)
            .execute()
    }

    func testReadsTheLimitAndHowManyListsTheAccountOwns() async throws {
        let store = SupabaseListAllowanceStore(accountSession: IntegrationTestSupport.accountSession(for: accountID))

        let allowance = try await store.listAllowance()

        XCTAssertEqual(allowance.limit, 5)
        let owned = try await ownedListCount()
        XCTAssertEqual(allowance.owned, owned)
    }

    func testAListOverTheLimitIsRefusedAsTheListLimit() async throws {
        let session = IntegrationTestSupport.accountSession(for: accountID)
        let store = SupabaseListAllowanceStore(accountSession: session)
        let repository = SupabaseSchemaRepository(accountSession: session)
        var allowance = try await store.listAllowance()
        while !allowance.isAtLimit {
            createdListIDs.append(try await repository.create(list: ListDetails(name: "Filler"), schema: SchemaDraft()))
            allowance = try await store.listAllowance()
        }

        do {
            createdListIDs.append(try await repository.create(list: ListDetails(name: "One too many"), schema: SchemaDraft()))
            XCTFail("a List over the limit was created")
        } catch {
            XCTAssertEqual(error as? SchemaRepositoryError, .listLimitReached)
        }
    }

    private func ownedListCount() async throws -> Int {
        let response = try await IntegrationTestSupport.serviceRoleClient
            .from("list")
            .select("id", head: true, count: .exact)
            .eq("account_id", value: accountID)
            .execute()
        return response.count ?? 0
    }
}
