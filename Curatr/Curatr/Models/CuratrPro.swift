import Foundation

/// Curatr Pro: the one subscription (CONTEXT.md, Entitlement; ADR-0014). It lifts the List limit
/// and buys Voice Entries every month. Never a "tier" or a "plan".
enum CuratrPro {
    static let name = "Curatr Pro"

    /// What the paywall says Curatr Pro includes: only paid features that have shipped, so it
    /// never promises one that hasn't. It says "Themes" and never how many, since more ship in later
    /// updates. Spreadsheet Export and Import (#250) are one line: Excel import hasn't shipped, so it
    /// says spreadsheets, never Excel. `monthlyVoiceEntries` is the server's number, `nil` until it has said.
    static func includes(monthlyVoiceEntries: Int?) -> [String] {
        let voiceEntries = monthlyVoiceEntries.map { "\($0) Voice Entries every month" } ?? "Voice Entries every month"
        return ["No List limit", voiceEntries, "Themes", "Export and import spreadsheets"]
    }
}

/// Why the one paywall is showing, which it opens with before what Curatr Pro includes. Each
/// feature that sells Curatr Pro adds its own case.
enum PaywallReason: Equatable, Sendable {
    /// The Trial Grant is spent.
    case voiceEntriesUsed
    /// The Account owns as many Lists as it may without Curatr Pro. The number is the server's, or
    /// `nil` when the server refused a List before the app had read it.
    case listLimit(Int?)
    /// Opened from the Account's own Profile, with no limit met.
    case subscribe
    /// Keep, on a paid theme being previewed. Its name, from the registry (`ThemeChoice`).
    case theme(String)
    /// Export to Spreadsheet, from a List the Account owns.
    case spreadsheetExport
    /// Import from Spreadsheet, into a List the Account owns.
    case spreadsheetImport

    var headline: String {
        switch self {
        case .voiceEntriesUsed:
            return "You've used the Voice Entries you had to try"
        case .listLimit(let limit?):
            return "You have \(limit) Lists, the most without \(CuratrPro.name)"
        case .listLimit(nil):
            return "You have the most Lists you can without \(CuratrPro.name)"
        case .subscribe:
            return "Get more from Curatr"
        case .theme(let name):
            return "\(name) comes with \(CuratrPro.name)"
        case .spreadsheetExport:
            return "Export to Spreadsheet comes with \(CuratrPro.name)"
        case .spreadsheetImport:
            return "Import from Spreadsheet comes with \(CuratrPro.name)"
        }
    }

    /// Never suggests paying is the only way to keep using what's there: typing is free, and every
    /// List already made stays open.
    var message: String? {
        switch self {
        case .voiceEntriesUsed:
            return "Typing an Entry is always free."
        case .listLimit:
            return "Every List you have stays yours to open, edit, share and add to."
        case .subscribe:
            return nil
        case .theme:
            return "Curatr's own look, light or dark, is always free."
        case .spreadsheetExport:
            return SpreadsheetCopy.photosNotIncluded
        case .spreadsheetImport:
            return "Typing an Entry is always free."
        }
    }
}
