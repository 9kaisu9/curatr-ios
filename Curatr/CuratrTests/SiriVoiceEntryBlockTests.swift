import XCTest
@testable import Curatr

/// Why Siri can't start a Voice Entry (#234), and where Curatr can put it right.
final class SiriVoiceEntryBlockTests: XCTestCase {
    private let accountID = AccountID(rawValue: UUID())

    private func backend(
        consent: VoiceEntryConsentStatus? = .accepted,
        consentError: Error? = nil,
        entitlement: VoiceEntryAllowanceStore = FakeEntitlement(),
        lists: [ListID: ListDetails] = [ListID(): ListDetails(name: "Coffee")],
        watched: [WatchedList] = []
    ) -> SiriBackend {
        SiriBackend(
            accountID: accountID,
            schemaRepository: FakeSchemaRepository(listDetailsByListID: lists),
            sharingRepository: FakeSharingRepository(watchedLists: watched),
            entryRepository: FakeEntryRepository(),
            extractor: FakeEntryExtractor(),
            consentStore: FakeVoiceEntryConsentStore(
                statusesByAccountID: consent.map { [accountID: $0] } ?? [:], statusError: consentError
            ),
            allowanceStore: entitlement
        )
    }

    private func block(isOnline: Bool = true, _ backend: SiriBackend?) async -> SiriVoiceEntryBlock? {
        switch await SiriVoiceEntryStart.check(isOnline: isOnline, backend: backend) {
        case .ready: nil
        case let .blocked(block): block
        }
    }

    func testNothingInTheWayIsReadyWithTheListsToOffer() async {
        guard case let .ready(lists) = await SiriVoiceEntryStart.check(isOnline: true, backend: backend()) else {
            return XCTFail("blocked")
        }
        XCTAssertEqual(lists.all.map(\.details.name), ["Coffee"])
    }

    func testOfflineIsSaidFirstAndHasNothingToOpen() async {
        let block = await block(isOnline: false, nil)

        XCTAssertEqual(block, .unreachable)
        XCTAssertNil(block?.opening)
    }

    func testSignedOutOffersSignIn() async {
        let block = await block(nil)

        XCTAssertEqual(block, .notSignedIn)
        XCTAssertEqual(block?.opening, .signIn)
    }

    func testConsentNeverGivenOrDeclinedOffersTheConsentScreen() async {
        for consent in [nil, VoiceEntryConsentStatus.declined] {
            let block = await block(backend(consent: consent))
            XCTAssertEqual(block, .noConsent)
            XCTAssertEqual(block?.opening, .voiceEntryConsent)
        }
    }

    /// Fail closed, as Add Entry's mic does: nothing is sent on an unknown consent.
    func testConsentThatCannotBeReadBlocks() async {
        let block = await block(backend(consentError: URLError(.notConnectedToInternet)))

        XCTAssertEqual(block, .unreachable)
    }

    func testASpentTrialGrantOffersCuratrPro() async {
        let block = await block(backend(entitlement: FakeEntitlement(trialGrantRemaining: 0)))

        XCTAssertEqual(block, .trialGrantSpent)
        XCTAssertEqual(block?.opening, .curatrPro)
    }

    func testASpentMonthSaysWhenMoreArriveAndOffersNothingToBuy() async {
        let spent = VoiceEntryAllowance(
            kind: .monthly, allowance: 100, remaining: 0,
            resetsAt: Date(timeIntervalSince1970: 1_798_761_600), monthlyAllowance: 100
        )
        let block = await block(backend(entitlement: FixedAllowanceStore(value: spent)))

        XCTAssertNil(block?.opening)
        XCTAssertEqual(
            block.map { String(localized: $0.reason(locale: Locale(identifier: "en_GB"))) },
            "You've used all of this month's Voice Entries, and more arrive on 1 January."
        )
    }

    func testOnlyViewableListsCountsAsNone() async {
        let viewed = ListSummary(id: ListID(), details: ListDetails(name: "Books"), access: .watching(.view, invited: true))
        let block = await block(backend(lists: [:], watched: [.available(viewed)]))

        XCTAssertEqual(block, .noEditableLists)
        XCTAssertNil(block?.opening)
    }

    func testEveryReasonIsOneSentence() {
        let blocks: [SiriVoiceEntryBlock] = [
            .unreachable, .notSignedIn, .noConsent, .trialGrantSpent, .monthSpent(nil), .monthSpent(.now), .noEditableLists,
        ]
        for block in blocks {
            let reason = String(localized: block.reason(locale: Locale(identifier: "en_US")))
            XCTAssertEqual(reason.filter { $0 == "." }.count, 1, reason)
            XCTAssertTrue(reason.hasSuffix("."), reason)
        }
    }
}

private struct FixedAllowanceStore: VoiceEntryAllowanceStore {
    let value: VoiceEntryAllowance
    func allowance() async throws -> VoiceEntryAllowance { value }
}
