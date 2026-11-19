import Supabase
import XCTest
@testable import Curatr

/// #249: Curatr Pro, the one subscription — the List limit as the app reads it, the server's
/// refusal, and what the one paywall says for each reason it opens.
final class CuratrProTests: XCTestCase {
    // MARK: Decoding `my_list_allowance`

    func testDecodesALimitedRow() throws {
        let allowance = try ListAllowance.decode(fromRPC: Data(#"{"list_limit":5,"owned":3}"#.utf8))

        XCTAssertEqual(allowance, ListAllowance(limit: 5, owned: 3))
    }

    func testAnAbsentLimitIsNoListLimit() throws {
        let allowance = try ListAllowance.decode(fromRPC: Data(#"{"list_limit":null,"owned":12}"#.utf8))

        XCTAssertEqual(allowance, ListAllowance(limit: nil, owned: 12))
        XCTAssertFalse(allowance.isAtLimit)
    }

    // MARK: Whether Create List opens on the paywall

    func testRoomForOneMoreIsNotAtTheLimit() {
        XCTAssertFalse(ListAllowance(limit: 5, owned: 4).isAtLimit)
    }

    func testOwningTheLimitIsAtIt() {
        XCTAssertTrue(ListAllowance(limit: 5, owned: 5).isAtLimit)
    }

    /// The number was lowered, or a subscription lapsed: nothing is taken away, but no new List.
    func testOwningMoreThanTheLimitIsAtIt() {
        XCTAssertTrue(ListAllowance(limit: 5, owned: 8).isAtLimit)
    }

    // MARK: The server's refusal

    func testTheListLimitSQLStateIsItsOwnError() {
        let error = PostgrestError(code: "CT022", message: "list_limit_reached")

        XCTAssertEqual(SchemaRepositoryError.classify(error, otherwise: .saveFailed), .listLimitReached)
    }

    func testTheListLimitErrorNamesCuratrPro() {
        XCTAssertTrue(SchemaRepositoryError.listLimitReached.localizedDescription.contains("Curatr Pro"))
    }

    // MARK: The paywall's reasons

    func testRunningOutOfVoiceEntriesSaysSo() {
        XCTAssertEqual(PaywallReason.voiceEntriesUsed.headline, "You've used the Voice Entries you had to try")
    }

    func testTheListLimitSaysTheNumberFromTheServer() {
        XCTAssertEqual(PaywallReason.listLimit(7).headline, "You have 7 Lists, the most without Curatr Pro")
    }

    func testTheListLimitWithoutANumberStillSaysWhy() {
        XCTAssertEqual(PaywallReason.listLimit(nil).headline, "You have the most Lists you can without Curatr Pro")
    }

    /// Over the limit, nothing is locked (ADR-0014), and the paywall says so.
    func testTheListLimitPromisesEveryListStays() throws {
        let message = try XCTUnwrap(PaywallReason.listLimit(5).message)

        XCTAssertTrue(message.contains("open, edit, share and add to"), message)
    }

    func testTypingStaysFreeWhenVoiceEntriesRunOut() throws {
        let message = try XCTUnwrap(PaywallReason.voiceEntriesUsed.message)

        XCTAssertTrue(message.contains("Typing an Entry is always free"), message)
    }

    // MARK: What Curatr Pro includes

    func testIncludesNoListLimitAndTheServersMonthlyVoiceEntries() {
        XCTAssertEqual(CuratrPro.includes(monthlyVoiceEntries: 150), ["No List limit", "150 Voice Entries every month", "Themes", "Export and import spreadsheets"])
    }

    func testIncludesVoiceEntriesWithoutANumberWhenTheServerHasntSaid() {
        XCTAssertEqual(CuratrPro.includes(monthlyVoiceEntries: nil), ["No List limit", "Voice Entries every month", "Themes", "Export and import spreadsheets"])
    }

    /// Only paid features that have shipped. Fonts come with a theme, never on their own (#251).
    func testPromisesNothingThatHasntShipped() {
        let everything = CuratrPro.includes(monthlyVoiceEntries: 100).joined(separator: " ").lowercased()
        for unshipped in ["font", "excel import"] {
            XCTAssertFalse(everything.contains(unshipped), "promises \(unshipped)")
        }
    }

    // MARK: Spreadsheets (#250)

    /// Export never suggests paying is the only way to get your data: Your Data is free.
    func testExportsReasonPointsToYourDataAndSaysPhotosArentIncluded() {
        XCTAssertEqual(PaywallReason.spreadsheetExport.headline, "Export to Spreadsheet comes with Curatr Pro")
        XCTAssertEqual(
            PaywallReason.spreadsheetExport.message,
            "Photos aren't included. A full copy of all your data, Photos too, is always free from Your Data on your Profile."
        )
    }

    func testImportsReasonSaysTypingStaysFree() {
        XCTAssertEqual(PaywallReason.spreadsheetImport.headline, "Import from Spreadsheet comes with Curatr Pro")
        XCTAssertEqual(PaywallReason.spreadsheetImport.message, "Typing an Entry is always free.")
    }

    // MARK: Themes (#251)

    /// Keep on a previewed theme opens the paywall saying which, and that the free looks stay free.
    func testAThemesReasonNamesIt() {
        XCTAssertEqual(PaywallReason.theme("Flat").headline, "Flat comes with Curatr Pro")
        XCTAssertEqual(PaywallReason.theme("Flat").message, "Curatr's own look, light or dark, is always free.")
    }

    /// The paywall says "themes", and never how many.
    func testNothingSaysHowManyThemesThereAre() {
        let lines = CuratrPro.includes(monthlyVoiceEntries: 100) + [PaywallReason.theme("Flat").headline]
        for line in lines where line.lowercased().contains("theme") {
            XCTAssertNil(line.rangeOfCharacter(from: .decimalDigits), line)
        }
    }
}
