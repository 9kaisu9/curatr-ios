import Foundation
import Supabase

/// The real `ModerationRepository`: Reports and moderation notices against Postgres (#93).
///
/// Every call is an RPC (see the `report_and_quarantine` and `report_a_profile` migrations):
/// `report`, `quarantine` and `list_hold` have no client access at all, so a Report can't be read
/// back by anyone the app signs in as.
actor SupabaseModerationRepository: ModerationRepository {
    private let client: SupabaseClient

    init(accountSession: AccountSession) {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await accountSession.accessToken() }))
        )
    }

    func submitReport(_ draft: ReportDraft, about subject: ReportSubject) async throws -> ReportID {
        guard draft.issues.isEmpty, let category = draft.category else { throw ModerationRepositoryError.saveFailed }
        let details = draft.trimmedDetails
        do {
            let reportID: UUID = switch subject {
            case let .list(listID):
                try await submit("submit_report", SubmitReportParams(listID: listID, entryID: nil, category: category, details: details))
            case let .entry(entryID, listID):
                try await submit("submit_report", SubmitReportParams(listID: listID, entryID: entryID, category: category, details: details))
            case let .profile(handle):
                try await submit("submit_profile_report", SubmitProfileReportParams(handle: handle, category: category, details: details))
            }
            return ReportID(rawValue: reportID)
        } catch {
            throw ModerationRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    func submitIntimateImageReport(
        _ draft: IntimateImageReportDraft,
        about entryID: EntryID,
        in listID: ListID
    ) async throws -> ReportID {
        guard draft.issues.isEmpty, let subjectRole = draft.subjectRole else { throw ModerationRepositoryError.saveFailed }
        do {
            let params = SubmitIntimateImageReportParams(
                listID: listID.rawValue,
                entryID: entryID.rawValue,
                subjectRole: subjectRole.rawValue,
                declared: draft.declared,
                email: draft.trimmedEmail,
                details: draft.trimmedDetails
            )
            return ReportID(rawValue: try await submit("submit_intimate_image_report", params))
        } catch {
            throw ModerationRepositoryError.classify(error, otherwise: .saveFailed)
        }
    }

    private func submit(_ function: String, _ params: some Encodable & Sendable) async throws -> UUID {
        try await client.rpc(function, params: params).execute().value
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
    let listID: ListID
    /// Nil for a Report on the List as a whole.
    let entryID: EntryID?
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
        try container.encode(listID.rawValue, forKey: .listID)
        if let entryID {
            try container.encode(entryID.rawValue, forKey: .entryID)
        } else {
            try container.encodeNil(forKey: .entryID)
        }
        try container.encode(category, forKey: .category)
        try container.encode(details, forKey: .details)
    }
}

/// Encoded under `submit_profile_report`'s argument names.
struct SubmitProfileReportParams: Encodable, Sendable {
    let handle: String
    let category: ReportCategory
    let details: String

    enum CodingKeys: String, CodingKey {
        case handle = "p_handle"
        case category = "p_category"
        case details = "p_details"
    }
}

/// Encoded under `submit_intimate_image_report`'s argument names.
struct SubmitIntimateImageReportParams: Encodable, Sendable {
    let listID: UUID
    let entryID: UUID
    let subjectRole: String
    let declared: Bool
    let email: String
    let details: String

    enum CodingKeys: String, CodingKey {
        case listID = "p_list_id"
        case entryID = "p_entry_id"
        case subjectRole = "p_subject_role"
        case declared = "p_declared"
        case email = "p_email"
        case details = "p_details"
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
    /// Quarantine or a Profile hold: only ever the category.
    struct Notice: Decodable, Sendable {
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

    let quarantine: Notice?
    let heldLists: [HeldList]
    let profileHold: Notice?
    let removal: Removal?

    /// A Removal: the reason, and when it becomes final, as Postgres writes a timestamp.
    struct Removal: Decodable, Sendable {
        let reason: AccountRemoval.Reason
        let endsAt: Date

        enum CodingKeys: String, CodingKey {
            case reason
            case endsAt = "ends_at"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            reason = try container.decode(AccountRemoval.Reason.self, forKey: .reason)
            let text = try container.decode(String.self, forKey: .endsAt)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions.insert(.withFractionalSeconds)
            guard let date = formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text) else {
                throw DecodingError.dataCorruptedError(forKey: .endsAt, in: container, debugDescription: "bad ends_at \(text)")
            }
            endsAt = date
        }
    }

    enum CodingKeys: String, CodingKey {
        case quarantine
        case heldLists = "held_lists"
        case profileHold = "profile_hold"
        case removal
    }

    var notices: ModerationNotices {
        ModerationNotices(
            quarantine: quarantine?.category,
            heldLists: Dictionary(heldLists.map { (ListID(rawValue: $0.listID), $0.category) }, uniquingKeysWith: { first, _ in first }),
            profileHold: profileHold?.category,
            removal: removal.map { AccountRemoval(reason: $0.reason, endsAt: $0.endsAt) }
        )
    }
}
