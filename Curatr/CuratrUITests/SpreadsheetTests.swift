import XCTest

/// Spreadsheet Export and Import (#250) on the Owner test Account's "Books I've Read": Author is
/// required, Genre offers Fiction and Non-Fiction, and Rating is on. Without Curatr Pro each opens
/// the paywall with its own reason; with it (`-fakeCuratrPro YES`), export offers CSV and Excel,
/// and import goes through matching, preview, result and Undo Import, the file standing in for the
/// system picker (`-fakeSpreadsheetCSV`, base64, since a launch argument loses its line breaks).
final class SpreadsheetTests: XCTestCase {
    private var app: XCUIApplication!

    /// "Title" isn't a name Curatr knows, so it's matched to Name by hand. The fourth row has no
    /// Author, so it's skipped; "Poetry" matches no Genre, so it's left blank; Pages is ignored.
    private let csv = [
        "Title,Author,Genre,Rating,Pages",
        "Never Let Me Go,Kazuo Ishiguro,Fiction,8.5,288",
        "Sapiens,Yuval Noah Harari,Non-Fiction,7,443",
        "The Waste Land,T. S. Eliot,Poetry,9,64",
        "Untitled draft,,Fiction,,12",
    ].joined(separator: "\n")

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        app?.terminate()
    }

    func testWithoutCuratrProEachOpensThePaywallWithItsOwnReason() {
        app = CuratrUITour.launchSignedIn()
        app.openList("Books I've Read")

        choose("Export to Spreadsheet")
        assertPaywall(reason: "Export to Spreadsheet comes with Curatr Pro")
        XCTAssertTrue(app.staticTexts[
            "Photos aren't included. A full copy of all your data, Photos too, is always free from Your Data on your Profile."
        ].exists)
        CuratrUITour.screenshot("spreadsheet-paywall-export")
        app.buttons["Close"].firstMatch.tap()

        choose("Import from Spreadsheet")
        assertPaywall(reason: "Import from Spreadsheet comes with Curatr Pro")
        CuratrUITour.screenshot("spreadsheet-paywall-import")
    }

    func testExportOffersCSVAndExcelAndSaysPhotosArentIncluded() {
        app = CuratrUITour.launchSignedIn(arguments: ["-fakeCuratrPro", "YES"])
        app.openList("Books I've Read")

        choose("Export to Spreadsheet")

        XCTAssertTrue(app.buttons["Export as CSV"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Export as Excel"].exists)
        XCTAssertTrue(app.staticTexts["export-photos-note"].exists)
        CuratrUITour.screenshot("spreadsheet-export")
    }

    func testImportMatchesPreviewsSavesAndUndoes() {
        app = CuratrUITour.launchSignedIn(arguments: ["-fakeCuratrPro", "YES", "-fakeSpreadsheetCSV", Data(csv.utf8).base64EncodedString()])
        app.openList("Books I've Read")
        choose("Import from Spreadsheet")
        let chooseFile = app.buttons["Choose a CSV File"]
        XCTAssertTrue(chooseFile.waitForExistence(timeout: 5))
        CuratrUITour.screenshot("spreadsheet-import-start")
        chooseFile.tap()

        let title = app.buttons["Title imports as"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the matching screen didn't open")
        XCTAssertEqual(title.value as? String, "Ignore")
        XCTAssertEqual(app.buttons["Author imports as"].value as? String, "Author")
        XCTAssertFalse(app.buttons["Preview"].isEnabled, "Preview is offered with nothing matched to Name")
        title.tap()
        app.buttons["Name"].firstMatch.tap()
        XCTAssertEqual(title.value as? String, "Name")
        CuratrUITour.screenshot("spreadsheet-import-matching")

        app.buttons["Preview"].tap()
        XCTAssertTrue(app.staticTexts["import-total-added"].waitForExistence(timeout: 5), "the preview didn't open")
        XCTAssertEqual(app.staticTexts["import-total-added"].label, "3 Entries to add")
        XCTAssertEqual(app.staticTexts["import-total-skipped"].label, "1 row skipped")
        XCTAssertEqual(app.staticTexts["import-total-blank"].label, "1 value left blank")
        CuratrUITour.screenshot("spreadsheet-import-preview")

        let importButton = app.buttons["Import 3 Entries"]
        for _ in 0..<4 where !importButton.isHittable { app.swipeUp() }
        importButton.tap()
        XCTAssertTrue(app.staticTexts["import-result"].waitForExistence(timeout: 5), "the result didn't show")
        XCTAssertEqual(app.staticTexts["import-result"].label, "Imported 3 Entries")
        CuratrUITour.screenshot("spreadsheet-import-result")

        app.buttons["Undo Import"].tap()
        XCTAssertTrue(app.staticTexts["import-undone"].waitForExistence(timeout: 5), "Undo Import didn't finish")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navBarTitle("Books I've Read").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Never Let Me Go"].exists, "an undone import left an Entry behind")
        XCTAssertTrue(app.staticTexts["The Remains of the Day"].exists, "Undo Import removed an Entry it hadn't added")
    }

    func testAListWithARequiredPhotoFieldCantImport() {
        app = CuratrUITour.launchSignedIn(arguments: ["-fakeCuratrPro", "YES", "-fakeRequiredPhotoField", "YES"])
        app.openList("Books I've Read")

        choose("Import from Spreadsheet")

        XCTAssertTrue(app.staticTexts["import-blocked"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Choose a CSV File"].exists)
        CuratrUITour.screenshot("spreadsheet-import-required-photo")
    }

    private func choose(_ action: String) {
        app.buttons["More"].tap()
        let item = app.buttons[action]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the List's menu doesn't offer \(action)")
        item.tap()
    }

    private func assertPaywall(reason: String, file: StaticString = #filePath, line: UInt = #line) {
        let headline = app.staticTexts["paywall-reason"]
        XCTAssertTrue(headline.waitForExistence(timeout: 5), "the paywall didn't open", file: file, line: line)
        XCTAssertEqual(headline.label, reason, file: file, line: line)
        XCTAssertTrue(app.staticTexts["Export and import spreadsheets"].exists, file: file, line: line)
    }
}
