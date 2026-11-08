import Foundation

/// How many Lists the Account may own, as the server says (#249, ADR-0014): `limit` Lists without
/// Curatr Pro, none with it. The app's copy is advisory — it opens the paywall before Create List
/// rather than after — and the server refuses a List over the limit whatever this says.
struct ListAllowance: Equatable, Sendable {
    /// `nil` is no List limit: Curatr Pro, billing grace included.
    let limit: Int?
    /// Every List the Account owns, Private or Public — never one it Watches or holds a grant on.
    let owned: Int

    /// Whether a new List would be refused. Owning more than the limit — it was lowered, or a
    /// subscription lapsed — locks nothing already owned; it only stops another.
    var isAtLimit: Bool {
        guard let limit else { return false }
        return owned >= limit
    }
}

extension ListAllowance {
    /// Decodes the single row `my_list_allowance` returns as a JSON object.
    static func decode(fromRPC data: Data) throws -> ListAllowance {
        let row = try JSONDecoder().decode(Row.self, from: data)
        return ListAllowance(limit: row.listLimit, owned: row.owned)
    }

    private struct Row: Decodable {
        let listLimit: Int?
        let owned: Int

        enum CodingKeys: String, CodingKey {
            case listLimit = "list_limit"
            case owned
        }
    }
}
