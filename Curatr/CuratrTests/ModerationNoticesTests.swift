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
            ModerationNotice.listHeldPrivate(.sexualContent)
        )
        XCTAssertNil(notices.notice(forOwnedList: otherListID))
        XCTAssertNil(notices.accountNotice)
    }

    func testQuarantineShowsOnHomeAndOnEveryOwnedList() {
        let notices = ModerationNotices(quarantine: .harassment, heldLists: [heldListID: .other])
        let quarantine = ModerationNotice.quarantine(.harassment)

        XCTAssertEqual(notices.accountNotice, quarantine)
        XCTAssertEqual(notices.notice(forOwnedList: otherListID), quarantine)
        XCTAssertEqual(notices.notice(forOwnedList: heldListID), quarantine, "Quarantine is the broader state, so it's the one shown")
    }

    func testAHeldProfileShowsOnTheAccountsOwnProfileOnly() {
        let notices = ModerationNotices(quarantine: nil, heldLists: [:], profileHold: .harassment)

        XCTAssertEqual(notices.ownProfileNotice, ModerationNotice.profileHeld(.harassment))
        XCTAssertNil(notices.accountNotice)
        XCTAssertNil(notices.notice(forOwnedList: heldListID))
    }

    func testQuarantineShowsOnTheOwnProfileToo() {
        let notices = ModerationNotices(quarantine: .illegal, heldLists: [:], profileHold: .harassment)

        XCTAssertEqual(
            notices.ownProfileNotice,
            ModerationNotice.quarantine(.illegal),
            "Quarantine is the broader state, so it's the one shown"
        )
        XCTAssertNil(ModerationNotices.none.ownProfileNotice)
    }

    func testARemovalShowsEverywhereInsteadOfTheQuarantineUnderneathIt() {
        let removal = AccountRemoval(reason: .underMinimumAge, endsAt: Date(timeIntervalSince1970: 1_800_000_000))
        let notices = ModerationNotices(quarantine: .other, heldLists: [heldListID: .harassment], removal: removal)

        XCTAssertEqual(notices.accountNotice, .removal(removal))
        XCTAssertEqual(notices.notice(forOwnedList: heldListID), .removal(removal))
        XCTAssertEqual(notices.ownProfileNotice, .removal(removal))
    }

    func testARemovalSaysWhyAndWhenItBecomesFinal() {
        let endsAt = Date(timeIntervalSince1970: 1_800_000_000)
        let underAge = ModerationNotice.removal(AccountRemoval(reason: .underMinimumAge, endsAt: endsAt))
        let proscribed = ModerationNotice.removal(AccountRemoval(reason: .proscribedOrganisation, endsAt: endsAt))

        XCTAssertEqual(underAge.title, "Your Account has been removed")
        XCTAssertTrue(underAge.message.contains("16 or older"))
        XCTAssertTrue(underAge.message.contains(endsAt.formatted(date: .long, time: .omitted)))
        XCTAssertTrue(proscribed.message.contains("proscribed organisation"))
    }

    func testANoticeNamesTheCategoryButNeverAnythingElseAboutTheReport() {
        let notice = ModerationNotice.listHeldPrivate(.violenceOrHate)

        XCTAssertTrue(notice.message.contains("Violence or hate"))
        XCTAssertEqual(ModerationNotice.contactEmail, "support@getcuratr.app")
    }
}
