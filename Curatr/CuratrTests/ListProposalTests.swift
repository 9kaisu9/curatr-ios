import XCTest
@testable import Curatr

/// A List Proposal (#245) fills in Create List the way a Starter does: Name, symbol icon,
/// description, Rating and Place, and its Fields — nothing required, the card left white.
final class ListProposalTests: XCTestCase {
    private let ramen = ListProposal(
        name: "Ramen Shops",
        symbol: "fork.knife",
        description: "Every bowl, ranked",
        ratingEnabled: true,
        placesEnabled: true,
        fields: [
            .init(name: "Broth", type: .singleSelect, options: ["Tonkotsu", "Shoyu"]),
            .init(name: "Toppings", type: .multiSelect, options: ["Egg", "Chashu"]),
            .init(name: "Spice (1–10)", type: .number, lowerBound: 1, upperBound: 10),
            .init(name: "Queue (min)", type: .number),
            .init(name: "Notes", type: .text),
            .init(name: "Visited", type: .date),
            .init(name: "Would go back", type: .boolean),
            .init(name: "Photos", type: .photo),
        ]
    )

    func testFillsInNameIconAndDescription() {
        let prefill = ListPrefill(proposal: ramen)

        XCTAssertEqual(prefill.name, "Ramen Shops")
        XCTAssertEqual(prefill.icon, .symbol(name: "fork.knife"))
        XCTAssertEqual(prefill.description, "Every bowl, ranked")
    }

    func testLeavesTheCardWhite() {
        XCTAssertEqual(ListPrefill(proposal: ramen).cardColor, .white)
    }

    func testFillsInRatingPlaceAndFieldsWithNothingRequired() {
        let schema = ListPrefill(proposal: ramen).schema

        XCTAssertTrue(schema.ratingEnabled)
        XCTAssertFalse(schema.ratingRequired)
        XCTAssertTrue(schema.placesEnabled)
        XCTAssertFalse(schema.placesRequired)
        XCTAssertEqual(schema.fields.map(\.name), [
            "Broth", "Toppings", "Spice (1–10)", "Queue (min)", "Notes", "Visited", "Would go back", "Photos",
        ])
        XCTAssertEqual(schema.fields.map(\.type), [
            .singleSelect, .multiSelect, .number, .number, .text, .date, .boolean, .photo,
        ])
        XCTAssertEqual(schema.fields.map(\.position), Array(0..<8))
        XCTAssertFalse(schema.fields.contains(where: \.isRequired))
        XCTAssertEqual(schema.fields[0].options.map(\.name), ["Tonkotsu", "Shoyu"])
        XCTAssertEqual(schema.fields[2].lowerBound, 1)
        XCTAssertEqual(schema.fields[2].upperBound, 10)
        XCTAssertNil(schema.fields[3].lowerBound)
        XCTAssertEqual(schema.validate(), [], "a proposal should save untouched")
    }

    func testRatingAndPlaceStayOffWhenNotProposed() {
        let plain = ListProposal(name: "Books", symbol: nil, description: "", ratingEnabled: false, placesEnabled: false, fields: [])
        let prefill = ListPrefill(proposal: plain)

        XCTAssertFalse(prefill.schema.ratingEnabled)
        XCTAssertFalse(prefill.schema.placesEnabled)
        XCTAssertNil(prefill.icon, "with no symbol, the icon is left for the user to pick")
    }

    /// Like a Starter, never stored: each read is a fresh set of Fields, linked to nothing.
    func testEachFillHasItsOwnFieldIDs() {
        let first = ListPrefill(proposal: ramen).schema.fields.map(\.id)
        let second = ListPrefill(proposal: ramen).schema.fields.map(\.id)
        XCTAssertTrue(Set(first).isDisjoint(with: second))
    }

    /// The same path a Starter takes into Create List.
    func testAStarterFillsInThroughTheSamePrefill() {
        let starter = Starter.all[0]
        let prefill = ListPrefill(starter: starter)

        XCTAssertEqual(prefill.name, starter.name)
        XCTAssertEqual(prefill.icon, starter.icon)
        XCTAssertEqual(prefill.cardColor, starter.cardColor)
        XCTAssertEqual(prefill.schema.fields.map(\.name), starter.schema.fields.map(\.name))
        XCTAssertNil(prefill.description, "a Starter leaves the description as it was")
    }

    // MARK: Describe a List's consent

    /// "Not Now" to Describe a List must not turn off Voice Entry an Account accepted earlier.
    func testDecliningDescribeAListLeavesAnEarlierVoiceEntryYes() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(statusesByAccountID: [accountID: .accepted], acceptedEarlierWording: [accountID])
        let access = ListProposalAccess(
            proposer: FakeListProposer(), transcriber: FakeTranscriber(), fallbackTranscriber: FakeTranscriber(),
            consentStore: store, accountID: accountID
        )

        try await access.recordConsent(false)

        let status = try await store.status(for: accountID)
        let consented = try await access.isConsented()
        XCTAssertEqual(status, .accepted)
        XCTAssertFalse(consented, "and Describe a List still asks next time")
    }

    func testAcceptingCoversDescribeAList() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore()
        let access = ListProposalAccess(
            proposer: FakeListProposer(), transcriber: FakeTranscriber(), fallbackTranscriber: FakeTranscriber(),
            consentStore: store, accountID: accountID
        )

        try await access.recordConsent(true)

        let consented = try await access.isConsented()
        XCTAssertTrue(consented)
    }
}
