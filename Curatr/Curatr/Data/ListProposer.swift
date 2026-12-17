import Foundation
import Supabase

/// The boundary between a description of a List, spoken or typed, and a `ListProposal` (#245). The
/// real conformance calls the `propose-list` Edge Function; nothing it's sent is stored.
protocol ListProposer: Sendable {
    func propose(description: String) async throws -> ListProposal
}

/// Why no proposal came back, as Create List says it.
enum ListProposerError: Error, Equatable, Sendable {
    /// The Account has described as many Lists today as `app_config` allows.
    case dailyLimitReached(limit: Int?)
    /// Anything else: nothing usable, a refusal, the network. Create List starts blank.
    case failed

    /// `propose-list` answers its daily limit with a 429 carrying the limit; everything else fails.
    static func classify(_ error: Error) -> ListProposerError {
        if let error = error as? ListProposerError { return error }
        if case let FunctionsError.httpError(code, data) = error, code == 429 {
            return .dailyLimitReached(limit: limit(in: data))
        }
        if case let TranscriberError.dailyLimitReached(limit) = error {
            return .dailyLimitReached(limit: limit)
        }
        return .failed
    }

    /// The limit a 429 from `propose-list` or `transcribe-audio` carries, if it says.
    static func limit(in body: Data) -> Int? {
        (try? JSONDecoder().decode(LimitBody.self, from: body))?.limit
    }

    private struct LimitBody: Decodable {
        let limit: Int?
    }
}

extension ListProposerError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .dailyLimitReached(let limit?):
            "You've described \(limit) Lists today, try again tomorrow"
        case .dailyLimitReached(nil):
            "You've described all the Lists you can today, try again tomorrow"
        case .failed:
            "Couldn't propose a List, start from here"
        }
    }
}
