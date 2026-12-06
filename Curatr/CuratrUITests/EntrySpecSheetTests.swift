import XCTest

/// The Entry screen's spec sheet (#282): a row per Field, each reading as one element, and the Place's
/// map as its last row.
final class EntrySpecSheetTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func testEachFieldIsARowThatReadsAsItsNameAndValue() {
        open("Kaffeine", fields: "every")

        assertRow("Visited, Sep 21, 2026")
        assertRow("Roast, Medium")
        assertRow("Flat White £, 3.6")
        assertRow("Would Return, Yes")
        assertRow("Takes Bookings, No")
        assertRow("Good For, Laptop work, Pastries, Quiet")
        assertRow("Wi-Fi Password, No value")
        // XCUITest lists a row's parts under it even where VoiceOver reads only the row, so it can't
        // show that the name isn't read apart.
    }

    func testAPhotoInTheSheetOpensInTheViewer() {
        open("Kaffeine", fields: "every")

        assertRow("Menu Photos, 2 photos")
        let photo = app.buttons.matching(identifier: "Open photo").element(boundBy: 1)
        scroll(to: photo)
        photo.tap()
        let count = app.staticTexts["PhotoViewerCount"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "the Photo didn't open")
        // The Main Photo leads, then the Field's two.
        XCTAssertEqual(count.label, "3 of 3")
    }

    func testTheMapIsTheSheetsLastRowAndOffersTheMaps() {
        open("Kaffeine", fields: "every")

        let map = app.buttons["Map of Kaffeine"]
        scroll(to: map)
        map.tap()
        XCTAssertTrue(app.dialogButton("This List's Map").waitForExistence(timeout: 5))
        XCTAssertTrue(app.dialogButton("Apple Maps").exists)
        XCTAssertTrue(app.dialogButton("Google Maps").exists)
    }

    func testWithNoFieldsTheSheetIsTheMapAlone() {
        open("Monmouth Coffee", fields: "none")

        XCTAssertTrue(app.buttons["Map of Monmouth Coffee"].exists)
        CuratrUITour.screenshot("spec-sheet-map-only")
    }

    func testWithNoFieldsOrPlaceThereIsNoSheet() {
        open("The cart by the canal", fields: "none")

        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Map of'")).firstMatch.exists)
        CuratrUITour.screenshot("spec-sheet-none")
    }

    func testScreenshots() {
        for (name, color) in [("default", "default"), ("black", "#000000"), ("teal", "#5FD9D0"), ("light-hex", "#DFF5E1")] {
            showSheet(as: name, color: color)
        }
        showSheet(as: "largest-text", color: "default", largestText: true)
    }

    private func showSheet(as name: String, color: String, largestText: Bool = false) {
        open("Kaffeine", fields: "every", color: color, largestText: largestText)
        CuratrUITour.screenshot("spec-sheet-\(name)-1")
        for page in 2...(largestText ? 5 : 3) {
            app.swipeUp()
            CuratrUITour.screenshot("spec-sheet-\(name)-\(page)")
        }
        app.terminate()
    }

    private func open(_ entry: String, fields: String, color: String? = nil, largestText: Bool = false) {
        let arguments = ["-fakeCoffeeSpotsFields", fields] + (color.map { ["-fakeSymbolListColor", $0] } ?? [])
        app = CuratrUITour.launchSignedIn(largestText: largestText, arguments: arguments)
        app.openList("Coffee Spots")
        // Searched for, since at the largest text a row low down sits under the search field.
        let search = app.textFields["Search by Name or Place"]
        search.tap()
        search.typeText("\(entry)\n")
        app.buttons.containing(.staticText, identifier: entry).firstMatch.tap()
        XCTAssertTrue(app.navBarTitle(entry).waitForExistence(timeout: 5))
    }

    private func assertRow(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[label].waitForExistence(timeout: 2), "no row reads \"\(label)\"", file: file, line: line)
    }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
    }
}
