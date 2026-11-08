import Foundation

/// The Voice Entry dimension of an Account's Entitlement, as `my_voice_entry_allowance` reports it
/// (#92). An advisory copy only: the server decides, and `extract-entry` refuses a Voice Entry the
/// Account has no allowance for whatever this says. It exists so the record control can say how
/// many are left, and check before recording rather than after (#7).
struct VoiceEntryAllowance: Equatable, Sendable {
    enum Kind: String, Sendable {
        /// The one-time Trial Grant: never refreshes, gone once spent.
        case trialGrant = "trial_grant"
        /// A subscription's allowance for this calendar month, UTC.
        case monthly
    }

    /// What a tap on "Record a Voice Entry" leads to.
    enum Gate: Equatable {
        case record
        /// The Trial Grant is spent: a subscription is the only way to more.
        case paywall
        /// A subscriber has used this month's: nothing more to buy, only the 1st to wait for.
        case waitForReset(Date?)
    }

    let kind: Kind
    let allowance: Int
    let remaining: Int
    /// The first instant of next month (UTC) for `.monthly`; `nil` for the Trial Grant.
    let resetsAt: Date?
    /// What a subscription buys a month, whichever kind this is — for the paywall to say, since
    /// an Entitlement's numbers belong to the server, not to a release of the app (CONTEXT.md).
    let monthlyAllowance: Int

    /// Whether the Account has Curatr Pro: only a subscription holds a monthly allowance.
    var hasCuratrPro: Bool { kind == .monthly }

    var gate: Gate {
        if remaining > 0 { return .record }
        switch kind {
        case .trialGrant: return .paywall
        case .monthly: return .waitForReset(resetsAt)
        }
    }

    /// The line under "Speak an Entry" on an empty List (#179), telling someone who hasn't paid that
    /// trying it costs nothing. `nil` once the Trial Grant is spent, and for a subscriber — whose
    /// Voice Entries aren't free, and who shouldn't meet a counter on an empty List.
    var freeVoiceEntriesLine: String? {
        guard kind == .trialGrant, remaining > 0 else { return nil }
        return remaining == 1 ? "You have 1 free Voice Entry" : "You have \(remaining) free Voice Entries"
    }

    var summary: String { summary(locale: .current) }

    func summary(locale: Locale) -> String {
        switch kind {
        case .trialGrant:
            return "\(remaining) of \(allowance) Voice Entries left to try"
        case .monthly:
            guard let resetsAt else { return "\(remaining) of \(allowance) left this month" }
            return "\(remaining) of \(allowance) left this month · resets \(Self.resetDay(resetsAt, locale: locale))"
        }
    }

    /// The reset is midnight UTC, so the day is UTC's, not the phone's.
    static func resetDay(_ date: Date, locale: Locale) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: TimeZone(identifier: "UTC")!)
        style = style.day().month(.wide)
        return date.formatted(style)
    }
}

extension VoiceEntryAllowance {
    /// Decodes the single row `my_voice_entry_allowance` returns as a JSON object.
    static func decode(fromRPC data: Data) throws -> VoiceEntryAllowance {
        let row = try JSONDecoder().decode(Row.self, from: data)
        guard let kind = Kind(rawValue: row.kind) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "unknown kind \(row.kind)"))
        }
        var resetsAt: Date?
        if let text = row.resetsAt {
            guard let date = Self.postgresTimestamp(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "bad resets_at \(text)"))
            }
            resetsAt = date
        }
        return VoiceEntryAllowance(
            kind: kind,
            allowance: row.allowance,
            remaining: row.remaining,
            resetsAt: resetsAt,
            monthlyAllowance: row.monthlyAllowance
        )
    }

    private static func postgresTimestamp(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }

    private struct Row: Decodable {
        let kind: String
        let allowance: Int
        let remaining: Int
        let resetsAt: String?
        let monthlyAllowance: Int

        enum CodingKeys: String, CodingKey {
            case kind, allowance, remaining
            case resetsAt = "resets_at"
            case monthlyAllowance = "monthly_allowance"
        }
    }
}
