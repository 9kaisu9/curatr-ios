import Foundation
import Supabase

/// The real `ListProposer`: sends the description, with every symbol the icon picker offers so the
/// model can only choose one of those, to the `propose-list` Edge Function (#245).
actor SupabaseListProposer: ListProposer {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func propose(description: String) async throws -> ListProposal {
        do {
            let response: ProposeListResponse = try await client.functions.invoke(
                "propose-list",
                options: FunctionInvokeOptions(body: ProposeListRequestBody(description: description))
            )
            return response.proposal
        } catch {
            throw ListProposerError.classify(error)
        }
    }
}

/// `propose-list`'s request: `{description, symbols}`, matching `supabase/functions/propose-list/request.ts`.
struct ProposeListRequestBody: Encodable, Sendable {
    let description: String
    var symbols: [String] = ListSymbolCatalog.all.map(\.name)
}

/// `propose-list`'s answer, matching its `proposalBody`: every key present, a Field's missing
/// Options an empty array and its missing bounds null.
struct ProposeListResponse: Decodable, Sendable {
    let proposal: ListProposal

    private enum CodingKeys: String, CodingKey {
        case name, symbol, description, fields
        case ratingEnabled = "rating_enabled"
        case placesEnabled = "places_enabled"
    }

    private struct RawField: Decodable {
        let name: String
        let type: String
        let options: [String]?
        let lowerBound: Double?
        let upperBound: Double?

        private enum CodingKeys: String, CodingKey {
            case name, type, options
            case lowerBound = "lower_bound"
            case upperBound = "upper_bound"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fields = try container.decode([RawField].self, forKey: .fields)
        proposal = ListProposal(
            name: try container.decode(String.self, forKey: .name),
            symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
            description: try container.decode(String.self, forKey: .description),
            ratingEnabled: try container.decode(Bool.self, forKey: .ratingEnabled),
            placesEnabled: try container.decode(Bool.self, forKey: .placesEnabled),
            // A type a newer server knows and this build doesn't is left out, not fatal.
            fields: fields.compactMap { raw in
                FieldType(postgresValue: raw.type).map {
                    ListProposal.Field(
                        name: raw.name,
                        type: $0,
                        options: raw.options ?? [],
                        lowerBound: raw.lowerBound,
                        upperBound: raw.upperBound
                    )
                }
            }
        )
    }
}
