import XCTest
@testable import Curatr

/// Siri answers in the phone's language (#234), while the app's own screens stay as they are.
final class SiriTextTests: XCTestCase {
    private func german(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = Locale(identifier: "de_DE")
        return String(localized: resource)
    }

    func testAReasonIsSaidInGerman() {
        XCTAssertEqual(german(SiriVoiceEntryBlock.notSignedIn.reason()), "Du musst dich zuerst bei Curatr anmelden.")
    }

    func testEveryReasonAndErrorSiriCanMeetIsTranslated() {
        let blocks: [SiriVoiceEntryBlock] = [
            .unreachable, .notSignedIn, .noConsent, .trialGrantSpent, .monthSpent(nil), .monthSpent(.now), .noEditableLists,
        ]
        let errors: [Error] = [
            EntryExtractorError.quotaExhausted, EntryExtractorError.extractionFailed,
            EntryRepositoryError.entryCapReached, EntryRepositoryError.saveFailed,
            SchemaRepositoryError.listNotFound, SchemaRepositoryError.loadFailed,
        ]
        for text in blocks.map({ $0.reason() }) + errors.map(SiriText.text(for:)) {
            XCTAssertNotEqual(german(text), String(localized: text))
        }
    }

    func testTheEntryAndItsListKeepTheirPlacesInGerman() {
        XCTAssertEqual(german(SiriText.text("Added \("Padella") to \("Restaurants").")), "Padella wurde zu „Restaurants“ hinzugefügt.")
    }

    /// A List's Name, or "Save", in the app's own table would turn English screens half German.
    func testTheAppsOwnTextIsNotTranslated() throws {
        let german = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj").flatMap(Bundle.init(path:)))

        XCTAssertNil(german.path(forResource: "Localizable", ofType: "strings"))
    }
}
