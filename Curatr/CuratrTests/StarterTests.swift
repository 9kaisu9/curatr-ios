import UIKit
import XCTest
@testable import Curatr

final class StarterTests: XCTestCase {
    func testLeadsWithTheFamiliarOneThenTheUnusual() {
        XCTAssertEqual(
            Starter.all.map(\.name),
            [
                "Restaurants", "Daily Journal", "Chocolate Bars", "Public Toilets", "Concerts", "Dogs I've Met",
                "Hot Sauces", "Swimming Spots", "Hikes", "Board Games", "Döner", "Sunsets", "Ice Cream",
                "Playgrounds", "Street Art", "Croissants", "Museums", "Running Routes",
            ]
        )
    }

    /// A currency is right in one country only, so a price is a level: Low, Medium or High.
    func testNoPriceIsMoney() {
        for starter in Starter.all {
            for field in starter.schema.fields where field.name.localizedCaseInsensitiveContains("price") {
                XCTAssertEqual(field.type, .singleSelect, "\(starter.name): \(field.name)")
                XCTAssertEqual(field.options.map(\.name), ["Low", "Medium", "High"], "\(starter.name): \(field.name)")
            }
        }
    }

    func testEveryStarterSavesAsIs() {
        for starter in Starter.all {
            XCTAssertEqual(starter.schema.validate(), [], "\(starter.name) wouldn't save untouched")
        }
    }

    func testTogetherTheyShowEveryFieldTypeAndRatingAndPlace() {
        let types = Set(Starter.all.flatMap { $0.schema.fields.map(\.type) })

        XCTAssertEqual(types, Set(FieldType.allCases))
        XCTAssertTrue(Starter.all.contains { $0.schema.ratingEnabled })
        XCTAssertTrue(Starter.all.contains { $0.schema.placesEnabled })
    }

    func testEachStarterShowsAtLeastFiveFieldTypes() {
        for starter in Starter.all {
            XCTAssertGreaterThanOrEqual(Set(starter.schema.fields.map(\.type)).count, 5, starter.name)
        }
    }

    func testOnlyTheDecidedFieldsAreRequired() {
        let required = Starter.all.flatMap { starter in
            starter.schema.fields.filter(\.isRequired).map { "\(starter.name): \($0.name)" }
        }

        XCTAssertEqual(required, ["Daily Journal: Date", "Concerts: Date"])
        XCTAssertFalse(Starter.all.contains { $0.schema.ratingRequired }, "Rating is never required")
        XCTAssertEqual(
            Starter.all.filter { $0.schema.placesRequired }.map(\.name),
            ["Restaurants", "Public Toilets", "Swimming Spots", "Playgrounds", "Street Art"]
        )
    }

    func testNumberFieldsCarryTheirBounds() {
        let journal = Starter.all.first { $0.name == "Daily Journal" }!
        let slept = journal.schema.fields.first { $0.name == "Hours slept" }!
        XCTAssertEqual(slept.lowerBound, 0)
        XCTAssertEqual(slept.upperBound, 24)

        let chocolate = Starter.all.first { $0.name == "Chocolate Bars" }!
        let cocoa = chocolate.schema.fields.first { $0.name == "Cocoa %" }!
        XCTAssertEqual(cocoa.lowerBound, 0)
        XCTAssertEqual(cocoa.upperBound, 100)
    }

    func testFieldPositionsFollowTheirOrder() {
        for starter in Starter.all {
            XCTAssertEqual(starter.schema.fields.map(\.position), Array(starter.schema.fields.indices), starter.name)
        }
    }

    func testEveryIconIsOneTheIconPickerOffers() {
        for starter in Starter.all {
            guard case let .symbol(name, _, _) = starter.icon else {
                return XCTFail("\(starter.name) needs a symbol icon")
            }
            XCTAssertTrue(IconPickerModalView.options.contains(name), "\(starter.name): \(name)")
            XCTAssertNotNil(UIImage(systemName: name), "\(starter.name): no symbol named \(name)")
        }
    }

    func testEachUseHandsOutFreshIDsSoTwoListsNeverShareAField() {
        let first = Starter.all[0].schema.fields.map(\.id)
        let second = Starter.all[0].schema.fields.map(\.id)

        XCTAssertTrue(Set(first).isDisjoint(with: second))
    }
}
