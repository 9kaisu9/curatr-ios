import XCTest
@testable import Curatr

final class VoiceEntryAllowanceTests: XCTestCase {
    private let resetsAt = ISO8601DateFormatter().date(from: "2026-11-01T00:00:00Z")!

    // MARK: Decoding `my_voice_entry_allowance`

    func testDecodesATrialGrantRow() throws {
        let json = #"{"kind":"trial_grant","allowance":20,"used":3,"remaining":17,"resets_at":null,"monthly_allowance":100}"#

        let allowance = try VoiceEntryAllowance.decode(fromRPC: Data(json.utf8))

        XCTAssertEqual(allowance, VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 17, resetsAt: nil, monthlyAllowance: 100))
    }

    func testCarriesWhatASubscriptionWouldBuyFromTheServerNotTheApp() throws {
        let json = #"{"kind":"trial_grant","allowance":20,"used":20,"remaining":0,"resets_at":null,"monthly_allowance":150}"#

        let allowance = try VoiceEntryAllowance.decode(fromRPC: Data(json.utf8))

        XCTAssertEqual(allowance.monthlyAllowance, 150)
    }

    func testDecodesAMonthlyRowWithPostgresTimestamp() throws {
        let json = #"{"kind":"monthly","allowance":100,"used":57,"remaining":43,"resets_at":"2026-11-01T00:00:00+00:00","monthly_allowance":100}"#

        let allowance = try VoiceEntryAllowance.decode(fromRPC: Data(json.utf8))

        XCTAssertEqual(allowance, VoiceEntryAllowance(kind: .monthly, allowance: 100, remaining: 43, resetsAt: resetsAt, monthlyAllowance: 100))
    }

    // MARK: What a tap on "Record a Voice Entry" does

    func testAnyRemainingVoiceEntryRecords() {
        XCTAssertEqual(VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 1, resetsAt: nil, monthlyAllowance: 100).gate, .record)
        XCTAssertEqual(VoiceEntryAllowance(kind: .monthly, allowance: 100, remaining: 1, resetsAt: resetsAt, monthlyAllowance: 100).gate, .record)
    }

    func testASpentTrialGrantShowsThePaywall() {
        XCTAssertEqual(VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 0, resetsAt: nil, monthlyAllowance: 100).gate, .paywall)
    }

    /// A subscriber has nothing more to buy: the only way on is the 1st of next month (#7).
    func testASpentMonthlyAllowanceWaitsForTheReset() {
        XCTAssertEqual(
            VoiceEntryAllowance(kind: .monthly, allowance: 100, remaining: 0, resetsAt: resetsAt, monthlyAllowance: 100).gate,
            .waitForReset(resetsAt)
        )
    }

    // MARK: The count beside the microphone

    func testTrialGrantSummaryCountsWhatsLeftToTry() {
        let allowance = VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 17, resetsAt: nil, monthlyAllowance: 100)

        XCTAssertEqual(allowance.summary, "17 of 20 Voice Entries left to try")
    }

    /// The reset is midnight UTC, so the day shown is UTC's — not the day it happens to be wherever
    /// the phone is.
    func testMonthlySummaryCountsThisMonthAndNamesTheResetDayInUTC() {
        let allowance = VoiceEntryAllowance(kind: .monthly, allowance: 100, remaining: 43, resetsAt: resetsAt, monthlyAllowance: 100)

        XCTAssertEqual(
            allowance.summary(locale: Locale(identifier: "en_GB")),
            "43 of 100 left this month · resets 1 November"
        )
    }

    // MARK: The line under "Speak an Entry" on an empty List (#179)

    func testFreeLineCountsAnUnspentTrialGrant() {
        let allowance = VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 20, resetsAt: nil, monthlyAllowance: 100)

        XCTAssertEqual(allowance.freeVoiceEntriesLine, "You have 20 free Voice Entries")
    }

    func testFreeLineSaysOneInTheSingular() {
        let allowance = VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 1, resetsAt: nil, monthlyAllowance: 100)

        XCTAssertEqual(allowance.freeVoiceEntriesLine, "You have 1 free Voice Entry")
    }

    func testNoFreeLineOnceTheTrialGrantIsSpent() {
        let allowance = VoiceEntryAllowance(kind: .trialGrant, allowance: 20, remaining: 0, resetsAt: nil, monthlyAllowance: 100)

        XCTAssertNil(allowance.freeVoiceEntriesLine)
    }

    /// A subscriber's allowance was paid for: calling it free would be wrong, and a counter on an
    /// empty List would make it feel metered.
    func testNoFreeLineForASubscriber() {
        let allowance = VoiceEntryAllowance(kind: .monthly, allowance: 100, remaining: 97, resetsAt: resetsAt, monthlyAllowance: 100)

        XCTAssertNil(allowance.freeVoiceEntriesLine)
    }
}
