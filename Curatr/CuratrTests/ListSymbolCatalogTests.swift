import XCTest
@testable import Curatr

/// The symbols a List can take as its icon (#274): grouped for the picker, found by plain words.
final class ListSymbolCatalogTests: XCTestCase {
    func testSearchingAPlainWordFindsTheSymbolsItDescribes() {
        let found = ListSymbolCatalog.search("dinner").map(\.name)

        XCTAssertTrue(found.contains("fork.knife"), "\(found)")
    }

    func testEverySymbolIsARealSFSymbolOfferedOnce() {
        let names = ListSymbolCatalog.all.map(\.name)

        XCTAssertEqual(names.count, Set(names).count, "a symbol is offered twice")
        for name in names {
            XCTAssertNotNil(UIImage(systemName: name), "no SF Symbol named \(name)")
        }
    }

    /// Lists made before #274 hold names from the old, shorter set; each must still find its symbol
    /// in the picker, so its icon shows as picked when the List is edited.
    func testEveryNameAnOlderListHoldsStillResolves() {
        let older = [
            "list.bullet", "fork.knife", "cup.and.saucer", "wineglass", "birthday.cake",
            "airplane", "car.fill", "bicycle", "fuelpump", "map", "location", "globe",
            "film", "tv", "gamecontroller", "headphones", "music.note", "theatermasks",
            "figure.run", "sportscourt", "trophy", "medal", "basketball", "football",
            "tennisball", "dumbbell", "house", "bed.double", "sofa", "lamp.desk",
            "book", "graduationcap", "pencil", "doc.text", "leaf", "flame", "drop", "snowflake",
            "sun.max", "moon", "cloud", "cart", "bag", "creditcard", "gift",
            "laptopcomputer", "desktopcomputer", "camera", "phone", "wifi",
            "heart", "star", "flag", "person.2", "briefcase", "building.2",
            "pawprint", "toilet", "square.grid.3x3.fill", "figure.pool.swim", "mountain.2", "dice",
            "takeoutbag.and.cup.and.straw", "sun.horizon", "figure.play", "building.columns",
            "bookmark", "paintbrush", "hammer", "wrench.and.screwdriver", "key", "lightbulb",
        ]
        for name in older {
            XCTAssertNotNil(ListSymbolCatalog.canonical(name), name)
        }
    }

    func testAFilledNameResolvesToTheSymbolThePickerOffers() {
        XCTAssertEqual(ListSymbolCatalog.canonical("car.fill"), "car")
        XCTAssertEqual(ListSymbolCatalog.canonical("cup.and.saucer.fill"), "cup.and.saucer")
        XCTAssertEqual(ListSymbolCatalog.canonical("fork.knife"), "fork.knife")
    }

    func testANameThePickerDoesntKnowResolvesToNothing() {
        XCTAssertNil(ListSymbolCatalog.canonical("not.a.symbol"))
    }

    func testALabelIsThePlainNameThePickerGivesIt() {
        XCTAssertEqual(ListSymbolCatalog.label(for: "fork.knife"), "Restaurant")
        XCTAssertEqual(ListSymbolCatalog.label(for: "cup.and.saucer.fill"), "Coffee")
        XCTAssertEqual(ListSymbolCatalog.label(for: "not.a.symbol"), "not.a.symbol")
    }

    func testAnEmptySearchFindsEverySymbolInPickerOrder() {
        XCTAssertEqual(ListSymbolCatalog.search("  "), ListSymbolCatalog.all)
    }

    func testSearchIgnoresCaseAndMatchesTheLabel() {
        XCTAssertEqual(ListSymbolCatalog.search("LADYBIRD").map(\.name), ["ladybug"])
    }
}
