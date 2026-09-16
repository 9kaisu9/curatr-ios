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
}
