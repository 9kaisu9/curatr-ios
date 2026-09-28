import Foundation

/// Whether the device's current locale is one `SpeechTranscriber` supports — the one
/// client-decidable gate gating the Add Entry record control, computed with no `SpeechTranscriber`
/// instance and no device I/O so it's a plain, unit-testable function.
enum VoiceEntryLocale {
    /// The 30 locales `SpeechTranscriber` supports, per #17's bake-off. No Dutch, Polish, or
    /// Nordic languages.
    static let supportedIdentifiers: Set<String> = [
        "de_AT", "de_CH", "de_DE",
        "en_AU", "en_CA", "en_GB", "en_IE", "en_IN", "en_NZ", "en_SG", "en_US", "en_ZA",
        "es_CL", "es_ES", "es_MX", "es_US",
        "fr_BE", "fr_CA", "fr_CH", "fr_FR",
        "it_CH", "it_IT",
        "ja_JP",
        "ko_KR",
        "pt_BR", "pt_PT",
        "yue_CN",
        "zh_CN", "zh_HK", "zh_TW",
    ]

    /// `true` when `locale`'s language + region combination is one of the 30 supported. Built from
    /// `Locale.language`/`Locale.region` rather than `locale.identifier` directly, since the raw
    /// identifier's separator and casing aren't guaranteed to match this list's `xx_YY` form.
    static func isSupported(_ locale: Locale) -> Bool {
        guard let language = locale.language.languageCode?.identifier else { return false }
        guard let region = locale.region?.identifier else { return false }
        return supportedIdentifiers.contains("\(language)_\(region)")
    }
}
