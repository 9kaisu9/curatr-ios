import XCTest
@testable import Curatr

final class VoiceEntryLocaleTests: XCTestCase {
    func testExactlyThirtyLocalesAreSupported() {
        XCTAssertEqual(VoiceEntryLocale.supportedIdentifiers.count, 30)
    }

    func testIsSupportedIsTrueForAKnownSupportedLocale() {
        XCTAssertTrue(VoiceEntryLocale.isSupported(Locale(identifier: "en_US")))
        XCTAssertTrue(VoiceEntryLocale.isSupported(Locale(identifier: "en_GB")))
        XCTAssertTrue(VoiceEntryLocale.isSupported(Locale(identifier: "ja_JP")))
        XCTAssertTrue(VoiceEntryLocale.isSupported(Locale(identifier: "yue_CN")))
    }

    func testIsSupportedIsFalseForAnUnsupportedLocale() {
        XCTAssertFalse(VoiceEntryLocale.isSupported(Locale(identifier: "nl_NL")))
        XCTAssertFalse(VoiceEntryLocale.isSupported(Locale(identifier: "pl_PL")))
        XCTAssertFalse(VoiceEntryLocale.isSupported(Locale(identifier: "sv_SE")))
    }

    func testIsSupportedIsFalseForASupportedLanguageInAnUnsupportedRegion() {
        XCTAssertFalse(VoiceEntryLocale.isSupported(Locale(identifier: "en_FR")))
    }

    func testIsSupportedIsFalseWhenTheLocaleHasNoRegion() {
        XCTAssertFalse(VoiceEntryLocale.isSupported(Locale(identifier: "en")))
    }

    // MARK: spokenLocale

    /// The bug this function exists for: Curatr ships no German localization, so a German speaker
    /// in Germany gets `Locale.current == en_DE` — the app's UI fallback language against their
    /// real region. The spoken language has to come from `preferredLanguages` instead.
    func testSpokenLocaleTakesLanguageFromPreferredLanguagesNotCurrent() {
        let locale = VoiceEntryLocale.spokenLocale(
            preferredLanguages: ["de-DE"],
            current: Locale(identifier: "en_DE")
        )

        XCTAssertEqual(locale.language.languageCode?.identifier, "de")
        XCTAssertEqual(locale.region?.identifier, "DE")
        XCTAssertTrue(VoiceEntryLocale.isSupported(locale))
    }

    /// A preferred-language tag is often bare, carrying no region at all.
    func testSpokenLocaleBorrowsTheRegionFromCurrentWhenThePreferredLanguageHasNone() {
        let locale = VoiceEntryLocale.spokenLocale(
            preferredLanguages: ["de"],
            current: Locale(identifier: "en_DE")
        )

        XCTAssertEqual(locale.language.languageCode?.identifier, "de")
        XCTAssertEqual(locale.region?.identifier, "DE")
        XCTAssertTrue(VoiceEntryLocale.isSupported(locale))
    }

    func testSpokenLocalePrefersThePreferredLanguagesOwnRegionOverCurrents() {
        let locale = VoiceEntryLocale.spokenLocale(
            preferredLanguages: ["en-GB"],
            current: Locale(identifier: "en_DE")
        )

        XCTAssertEqual(locale.region?.identifier, "GB")
    }

    func testSpokenLocaleFallsBackToCurrentWhenThereAreNoPreferredLanguages() {
        let current = Locale(identifier: "en_US")

        let locale = VoiceEntryLocale.spokenLocale(preferredLanguages: [], current: current)

        XCTAssertEqual(locale.identifier, current.identifier)
    }

    /// Neither side carries a region, so there's nothing to combine — and `isSupported` then
    /// correctly refuses it rather than guessing a region.
    func testSpokenLocaleStaysRegionlessWhenNeitherSideHasARegion() {
        let locale = VoiceEntryLocale.spokenLocale(
            preferredLanguages: ["de"],
            current: Locale(identifier: "en")
        )

        XCTAssertNil(locale.region?.identifier)
        XCTAssertFalse(VoiceEntryLocale.isSupported(locale))
    }
}
