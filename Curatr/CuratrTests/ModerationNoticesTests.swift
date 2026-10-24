import XCTest
@testable import Curatr

final class ModerationNoticesTests: XCTestCase {
    private let heldListID = ListID()
    private let otherListID = ListID()

    func testAnAccountNobodyHasActedOnSeesNoNotice() {
        let notices = ModerationNotices.none

        XCTAssertNil(notices.accountNotice)
        XCTAssertNil(notices.notice(forOwnedList: heldListID))
    }

    func testAHeldListCarriesItsNoticeAndNoOtherListDoes() {
        let notices = ModerationNotices(quarantine: nil, heldLists: [heldListID: .sexualContent])

        XCTAssertEqual(
            notices.notice(forOwnedList: heldListID),
            ModerationNotice(kind: .listHeldPrivate, category: .sexualContent)
        )
        XCTAssertNil(notices.notice(forOwnedList: otherListID))
        XCTAssertNil(notices.accountNotice)
    }

    func testQuarantineShowsOnHomeAndOnEveryOwnedList() {
        let notices = ModerationNotices(quarantine: .harassment, heldLists: [heldListID: .other])
        let quarantine = ModerationNotice(kind: .quarantine, category: .harassment)

        XCTAssertEqual(notices.accountNotice, quarantine)
        XCTAssertEqual(notices.notice(forOwnedList: otherListID), quarantine)
        XCTAssertEqual(notices.notice(forOwnedList: heldListID), quarantine, "Quarantine is the broader state, so it's the one shown")
    }

    func testAHeldProfileShowsOnTheAccountsOwnProfileOnly() {
        let notices = ModerationNotices(quarantine: nil, heldLists: [:], profileHold: .harassment)

        XCTAssertEqual(notices.ownProfileNotice, ModerationNotice(kind: .profileHeld, category: .harassment))
        XCTAssertNil(notices.accountNotice)
        XCTAssertNil(notices.notice(forOwnedList: heldListID))
    }

    func testQuarantineShowsOnTheOwnProfileToo() {
        let notices = ModerationNotices(quarantine: .illegal, heldLists: [:], profileHold: .harassment)

        XCTAssertEqual(
            notices.ownProfileNotice,
            ModerationNotice(kind: .quarantine, category: .illegal),
            "Quarantine is the broader state, so it's the one shown"
        )
        XCTAssertNil(ModerationNotices.none.ownProfileNotice)
    }

    func testANoticeNamesTheCategoryButNeverAnythingElseAboutTheReport() {
        let notice = ModerationNotice(kind: .listHeldPrivate, category: .violenceOrHate)

        XCTAssertTrue(notice.message.contains("Violence or hate"))
        XCTAssertEqual(ModerationNotice.contactEmail, "support@getcuratr.app")
    }
}
