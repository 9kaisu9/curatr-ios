import XCTest
@testable import Curatr

/// Neobrutalism is Curatr's one theme while it's tried: free, light day and night.
final class ThemeRegistryTests: XCTestCase {
    func testNeobrutalismIsTheOneTheme() {
        XCTAssertEqual(ThemeChoice.all.map(\.name), ["Neobrutalism"])
        XCTAssertEqual(ThemeChoice.all.map(\.isPaid), [false])
        XCTAssertEqual(ThemeChoice.all.map(\.colorScheme), [.light])
    }

    /// It takes Follow System's ID, the default a fresh device has, so it draws with nothing stored.
    func testItsTheDefault() {
        XCTAssertEqual(ThemeChoice.all.map(\.id), [ThemeChoice.followSystemID])
        XCTAssertEqual(ThemeChoice.drawn(stored: nil, lastFree: nil, hasCuratrPro: false).name, "Neobrutalism")
    }

    /// A device that stored one of the themes taken out draws Neobrutalism, with or without Curatr Pro.
    func testAStoredThemeThatsGoneDrawsNeobrutalism() {
        for stored in ["light", "dark", "brutalist", "flat", "smooth"] {
            XCTAssertEqual(ThemeChoice.drawn(stored: stored, lastFree: "dark", hasCuratrPro: true).name, "Neobrutalism", stored)
        }
    }
}
