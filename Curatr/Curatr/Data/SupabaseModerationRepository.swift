import Foundation
import Supabase

/// The real `ModerationRepository`: Reports and moderation notices against Postgres (#93).
///
/// Every call is an RPC (see the `report_and_quarantine` migration): `report`, `quarantine` and
/// `list_hold` have no client access at all, so a Report can't be read back by anyone the app
/// signs in as.
actor SupabaseModerationRepository: ModerationRepository {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { accountSession.accessToken }))
        )
    }

    func submitReport(_ draft: ReportDraft, about subject: ReportSubject) async throws -> ReportID {
        guard draft.issues.isEmpty, let category = draft.category else { throw ModerationRepositoryError.saveFailed }
        do {
            let reportID: UUID = try await client
                .rpc("submit_report", params: SubmitReportParams(subject: subject, category: category, details: draft.trimmedDetails))
                .execute()
                .value
            return ReportID(rawValue: reportID)
        } catch {
            throw ModerationRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func addEmail(_ email: String, to report: ReportID) async throws {
        do {
            try await client
                .rpc("add_report_email", params: AddReportEmailParams(reportID: report.rawValue, email: email))
                .execute()
        } catch {
            throw ModerationRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func loadNotices() async throws -> ModerationNotices {
        do {
            let loaded: LoadedModerationNotices = try await client
                .rpc("load_moderation_notices")
                .execute()
                .value
            return loaded.notices
        } catch {
            throw ModerationRepositoryError.classify(error, otherwise: .loadFailed)
        }
    }
}

// MARK: - Parameters

/// Encoded under `submit_report`'s argument names, `p_entry_id` as an explicit null for a whole
/// List — PostgREST matches an RPC by the arguments it's given.
struct SubmitReportParams: Encodable, Sendable {
    let subject: ReportSubject
    let category: ReportCategory
    let details: String

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case entryID = "p_entry_id"
        case category = "p_category"
        case details = "p_details"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(subject.listID.rawValue, forKey: .listID)
        if let entryID = subject.entryID {
            try container.encode(entryID.rawValue, forKey: .entryID)
        } else {
            try container.encodeNil(forKey: .entryID)
        }
        try container.encode(category, forKey: .category)
        try container.encode(details, forKey: .details)
    }
}

struct AddReportEmailParams: Encodable, Sendable {
    let reportID: UUID
    let email: String

    enum CodingKeys: String, CodingKey {
        case reportID = "p_report_id"
        case email = "p_email"
    }
}

// MARK: - Read rows

/// What `load_moderation_notices` returns.
struct LoadedModerationNotices: Decodable, Sendable {
    struct Quarantine: Decodable, Sendable {
        let category: ReportCategory
    }

    struct HeldList: Decodable, Sendable {
        let listID: UUID
        let category: ReportCategory

        enum CodingKeys: String, CodingKey {
            case listID = "list_id"
            case category
        }
    }

    let quarantine: Quarantine?
    let heldLists: [HeldList]

    enum CodingKeys: String, CodingKey {
        case quarantine
        case heldLists = "held_lists"
    }

    var notices: ModerationNotices {
        ModerationNotices(
            quarantine: quarantine?.category,
            heldLists: Dictionary(heldLists.map { (ListID(rawValue: $0.listID), $0.category) }, uniquingKeysWith: { first, _ in first })
        )
    }
}
