import Foundation

/// The boundary between Create List and the server's List limit (#249). The real conformance is
/// `SupabaseListAllowanceStore`; `FakeEntitlement` stands in elsewhere.
protocol ListAllowanceStore: Sendable {
    func listAllowance() async throws -> ListAllowance
}
