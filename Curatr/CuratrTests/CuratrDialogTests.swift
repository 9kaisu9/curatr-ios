import XCTest
@testable import Curatr

final class CuratrDialogTests: XCTestCase {
    // MARK: Action sheet

    func testAnActionSheetKeepsItsChoicesInOrderAndSetsCancelApart() {
        let layout = CuratrActionSheetLayout(actions: [
            CuratrDialogAction("Take Photo") {},
            CuratrDialogAction("Choose from Library") {},
            CuratrDialogAction.cancel(),
        ])

        XCTAssertEqual(layout.choices.map(\.title), ["Take Photo", "Choose from Library"])
        XCTAssertEqual(layout.cancel.title, "Cancel")
    }

    func testAnActionSheetWithoutACancelGetsOne() {
        let layout = CuratrActionSheetLayout(actions: [
            CuratrDialogAction("Delete Entry", role: .destructive) {},
        ])

        XCTAssertEqual(layout.choices.map(\.title), ["Delete Entry"])
        XCTAssertEqual(layout.cancel.title, "Cancel")
        XCTAssertEqual(layout.cancel.role, .cancel)
    }

    func testAnActionSheetKeepsItsOwnCancelWording() {
        var resumed = false
        let layout = CuratrActionSheetLayout(actions: [
            CuratrDialogAction("Discard", role: .destructive) {},
            CuratrDialogAction("Keep Recording", role: .cancel) { resumed = true },
        ])

        XCTAssertEqual(layout.cancel.title, "Keep Recording")
        layout.cancel.action()
        XCTAssertTrue(resumed, "tapping outside must run the sheet's own Cancel")
    }

    // MARK: Dialog

    func testADialogPutsCancelLast() {
        let layout = CuratrDialogLayout(actions: [
            CuratrDialogAction.cancel("OK"),
            CuratrDialogAction("Retry", role: .primary) {},
        ])

        XCTAssertEqual(layout.actions.map(\.title), ["Retry", "OK"])
    }

    func testADialogWithADestructiveActionCantBeDismissedFromItsScrim() {
        XCTAssertFalse(CuratrDialogLayout(actions: [
            CuratrDialogAction("Delete", role: .destructive) {},
            CuratrDialogAction.cancel(),
        ]).scrimCancels)
        XCTAssertTrue(CuratrDialogLayout(actions: [CuratrDialogAction.cancel("OK")]).scrimCancels)
        XCTAssertFalse(CuratrDialogLayout(actions: [CuratrDialogAction("Got it", role: .primary) {}]).scrimCancels,
                       "with no Cancel there's nothing for the scrim to do")
    }

    // MARK: Wording

    func testDeleteListConfirmationNamesTheList() {
        XCTAssertEqual(DeleteListWording.title(listName: "Books I've Read"), "Delete \u{201C}Books I've Read\u{201D}?")
        XCTAssertEqual(DeleteListWording.confirm, "Delete List")
        XCTAssertEqual(
            DeleteListWording.message,
            "Its Entries and Photos are deleted with it, and anyone it's shared with or who Watches it loses it too. This can't be undone."
        )
    }

    func testLeaveListConfirmationSaysWhichDepartureItIs() {
        XCTAssertEqual(ListDeparture.leave.confirmationTitle(listName: "Restaurants"), "Leave List \u{201C}Restaurants\u{201D}?")
        XCTAssertEqual(ListDeparture.stopWatching.confirmationTitle(listName: "Coffee"), "Stop Watching \u{201C}Coffee\u{201D}?")
    }
}
