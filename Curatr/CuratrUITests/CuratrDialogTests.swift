import XCTest

/// `CuratrDialog` and `CuratrActionSheet` stand in for every `.alert` and `confirmationDialog`
/// (#153): each keeps its wording, Cancel changes nothing, a tap outside an action sheet cancels,
/// and the chosen action still does what it did.
final class CuratrDialogTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testDeletingAnEntry() {
        app.openList("Books I've Read")
        app.buttons.containing(.staticText, identifier: "Gödel, Escher, Bach").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Gödel, Escher, Bach").waitForExistence(timeout: 5))

        app.buttons["More"].tap()
        app.buttons["Delete Entry"].tap()
        XCTAssertTrue(app.staticTexts["Delete this Entry?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["It will be removed from this List."].exists)
        XCTAssertTrue(app.dialogButton("Cancel").exists)
        CuratrUITour.screenshot("delete-entry-sheet")

        app.tapOutside(atTop: true)
        XCTAssertTrue(app.staticTexts["Delete this Entry?"].waitForNonExistence(timeout: 5), "a tap outside didn't cancel")
        XCTAssertTrue(app.navBarTitle("Gödel, Escher, Bach").exists, "cancelling deleted the Entry")

        app.buttons["More"].tap()
        app.buttons["Delete Entry"].tap()
        app.dialogButton("Delete Entry").tap()
        XCTAssertTrue(app.navBarTitle("Books I've Read").waitForExistence(timeout: 5), "deleting didn't leave the Entry")
        XCTAssertFalse(app.staticTexts["Gödel, Escher, Bach"].waitForExistence(timeout: 2), "the Entry is still listed")
    }

    func testDeletingAListAsksByName() {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Books I've Read").press(forDuration: 1)
        app.buttons["Delete List"].tap()

        XCTAssertTrue(app.staticTexts["Delete \u{201C}Books I've Read\u{201D}?"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("delete-list-sheet")
        app.dialogButton("Cancel").tap()
        XCTAssertTrue(app.staticTexts["Delete \u{201C}Books I've Read\u{201D}?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.listCard("Books I've Read").exists, "Cancel deleted the List")
    }

    func testAnActionSheetStillFitsAtTheLargestText() {
        app.terminate()
        app = CuratrUITour.launchSignedIn(largestText: true)
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Books I've Read").press(forDuration: 1)
        app.buttons["Delete List"].tap()

        let cancel = app.dialogButton("Cancel")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        CuratrUITour.screenshot("delete-list-sheet-largest-text")
        XCTAssertTrue(cancel.isHittable, "Cancel is off the screen at the largest text")
        XCTAssertTrue(app.dialogButton("Delete List").isHittable || app.scrollViews.count > 0)
        cancel.tap()
        XCTAssertTrue(app.listCard("Books I've Read").waitForExistence(timeout: 5))
    }

    func testEditListDialogs() {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        app.listCard("Books I've Read").press(forDuration: 1)
        app.buttons["Edit List"].tap()

        // The List's image: a choice of sources.
        let addImage = app.buttons["Add"]
        XCTAssertTrue(addImage.waitForExistence(timeout: 5))
        addImage.tap()
        XCTAssertTrue(app.staticTexts["Choose an Image"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.dialogButton("Choose from Library").exists)
        XCTAssertTrue(app.dialogButton("Choose Icon").exists)
        CuratrUITour.screenshot("choose-image-sheet")
        app.dialogButton("Cancel").tap()
        XCTAssertTrue(app.staticTexts["Choose an Image"].waitForNonExistence(timeout: 5))

        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["Custom Fields"].waitForExistence(timeout: 5))

        // Deleting a Field.
        app.buttons.matching(identifier: "trash").element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["Delete Notes?"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("delete-field-sheet")
        app.dialogButton("Cancel").tap()
        XCTAssertTrue(app.staticTexts["Notes"].exists, "Cancel deleted the Field")

        // A Field whose Type is locked says why, in a dialog.
        app.buttons.matching(identifier: "chevron.down").element(boundBy: 0).tap()
        let lockedType = app.buttons["Number"].firstMatch
        XCTAssertTrue(lockedType.waitForExistence(timeout: 5))
        lockedType.tap()
        XCTAssertTrue(app.staticTexts["This Field's Type is locked"].waitForExistence(timeout: 5))
        CuratrUITour.screenshot("type-locked-dialog")
        app.dialogButton("OK").tap()
        XCTAssertTrue(app.staticTexts["This Field's Type is locked"].waitForNonExistence(timeout: 5))
    }

    func testOpeningAPlaceInMaps() {
        app.openList("Coffee Spots")
        app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Prufrock Coffee").waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Leather Ln'")).firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Open Prufrock Coffee in"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.dialogButton("Apple Maps").exists)
        XCTAssertTrue(app.dialogButton("Google Maps").exists)
        CuratrUITour.screenshot("open-in-maps-sheet")
        app.dialogButton("Cancel").tap()
        XCTAssertTrue(app.staticTexts["Open Prufrock Coffee in"].waitForNonExistence(timeout: 5))
    }
}
