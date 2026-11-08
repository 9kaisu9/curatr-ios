import XCTest
@testable import Curatr

final class ThemeRegistryTests: XCTestCase {
    /// The picker's order: the free choices first, then the paid themes.
    func testTheChoicesReadInTheOrderTheyreOffered() {
        XCTAssertEqual(
            ThemeChoice.all.map(\.name),
            ["Follow System", "Light", "Dark", "Brutalist", "Flat", "Smooth"]
        )
        XCTAssertEqual(ThemeChoice.all.map(\.isPaid), [false, false, false, true, true, true])
    }

    /// What a device stores is the ID, which outlives any rename, so these spellings can't change.
    /// The free three are the spellings the Appearance stored before themes, so an existing
    /// device's choice carries over.
    func testStoredIDs() {
        XCTAssertEqual(ThemeChoice.all.map(\.id), ["system", "light", "dark", "brutalist", "flat", "smooth"])
        for stored in ["light", "dark", "system"] {
            XCTAssertEqual(ThemeChoice.withID(stored)?.isPaid, false, stored)
        }
        XCTAssertEqual(ThemeChoice.storageKey, "appearance")
        XCTAssertEqual(ThemeChoice.lastFreeStorageKey, "lastFreeTheme")
    }

    func testIDsAreUnique() {
        XCTAssertEqual(Set(ThemeChoice.all.map(\.id)).count, ThemeChoice.all.count)
    }

    /// A paid theme is one look day and night, so it fixes what system-drawn parts look like.
    func testEachChoiceSaysWhatTheSystemDraws() {
        let schemes = ThemeChoice.all.map(\.colorScheme)
        XCTAssertEqual(schemes, [nil, .light, .dark, .light, .dark, .light])
    }
}
