import XCTest
@testable import Curatr

/// Siri answers in the phone's language (#234), while the app's own screens stay as they are.
final class SiriTextTests: XCTestCase {
    private func german(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = Locale(identifier: "de_DE")
        return String(localized: resource)
    }

    func testWhatSiriSaysIsTranslated() {
        XCTAssertEqual(german(SiriText.whichList), "Welche Liste?")
        XCTAssertEqual(german(SiriText.noLists), "Du hast noch keine Liste, zu der du etwas hinzufügen kannst.")
        XCTAssertEqual(german(SiriText.typeEntry), "Eintrag tippen")
        XCTAssertEqual(
            german(SiriText.howToAdd(to: "Restaurants")), "Das gehört in „Restaurants“. Wie möchtest du den Eintrag hinzufügen?"
        )
        XCTAssertNotEqual(german(SiriText.unreachable), String(localized: SiriText.unreachable))
    }

    /// A List's Name, or "Save", in the app's own table would turn English screens half German.
    func testTheAppsOwnTextIsNotTranslated() throws {
        let german = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj").flatMap(Bundle.init(path:)))

        XCTAssertNil(german.path(forResource: "Localizable", ofType: "strings"))
    }
}
