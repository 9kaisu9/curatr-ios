import XCTest
@testable import Curatr

/// Which Lists Siri may add an Entry to (#234), and which of them a spoken name means.
final class EditableListsTests: XCTestCase {
    private func list(_ name: String, _ access: ListAccess = .owner) -> ListSummary {
        ListSummary(id: ListID(), details: ListDetails(name: name), access: access)
    }

    func testOnlyListsTheAccountOwnsOrMayEditAreOffered() {
        let own = list("Coffee")
        let shared = list("Ramen", .watching(.edit, invited: true))
        let viewed = list("Books", .watching(.view, invited: true))
        let watched = list("Films", .watching(.view, invited: false))

        let lists = EditableLists(owned: [own], watched: [
            .available(viewed), .available(shared), .available(watched), .unavailable(listID: ListID(), name: "Gone"),
        ])

        XCTAssertEqual(lists.all, [own, shared])
    }

    // MARK: What a spoken name means

    func testASpokenNameMatchesWhateverItsCaseOrAccents() {
        let cafes = list("Cafés")
        let lists = EditableLists(owned: [list("Ramen"), cafes], watched: [])

        XCTAssertEqual(lists.matching("cafes"), [cafes])
    }

    func testAnExactNameWinsOverLongerOnes() {
        let coffee = list("Coffee")
        let lists = EditableLists(owned: [list("Coffee Spots"), coffee], watched: [])

        XCTAssertEqual(lists.matching("coffee"), [coffee])
    }

    func testANameMeaningSeveralListsMatchesThemAll() {
        let spots = list("Coffee Spots"), beans = list("Coffee Beans")
        let lists = EditableLists(owned: [spots, list("Ramen"), beans], watched: [])

        XCTAssertEqual(lists.matching("Coffee"), [spots, beans])
    }

    func testTheSameNameOnAnOwnAndASharedListMatchesBoth() {
        let own = list("Coffee"), shared = list("Coffee", .watching(.edit, invited: true))

        XCTAssertEqual(EditableLists(owned: [own], watched: [.available(shared)]).matching("Coffee"), [own, shared])
    }

    func testAViewOnlyListIsNeverMatched() {
        let viewed = list("Books", .watching(.view, invited: true))

        XCTAssertEqual(EditableLists(owned: [], watched: [.available(viewed)]).matching("Books"), [])
    }

    // MARK: Which List opens without asking

    func testTheListNamedOpens() {
        let coffee = list("Coffee")

        XCTAssertEqual(EditableLists(owned: [list("Ramen"), coffee], watched: []).toOpen(named: coffee.id.rawValue), coffee)
    }

    func testTheOnlyListOpensWithNoneNamed() {
        let coffee = list("Coffee")

        XCTAssertEqual(EditableLists(owned: [coffee], watched: []).toOpen(named: nil), coffee)
    }

    func testSeveralListsWithNoneNamedAreAskedAbout() {
        XCTAssertNil(EditableLists(owned: [list("Ramen"), list("Coffee")], watched: []).toOpen(named: nil))
    }

    /// Even when only one is left: it isn't the one that was asked for.
    func testAListNoLongerEditableIsNotSwappedForAnother() {
        XCTAssertNil(EditableLists(owned: [list("Coffee")], watched: []).toOpen(named: UUID()))
    }
}
