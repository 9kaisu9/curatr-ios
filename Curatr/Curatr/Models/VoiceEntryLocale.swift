import Foundation

/// Whether the locale the user actually speaks is one `SpeechTranscriber` supports. No longer the
/// gate on the Add Entry record control itself — cloud transcription (AssemblyAI, 99+ languages)
/// is the primary path now and isn't bounded by this list — but still exactly the check
/// `AppleOnDeviceTranscriber` needs before attempting the on-device fallback, since that path is
/// still `SpeechTranscriber` underneath. Every decision here is a plain function of its arguments,
/// needing no `SpeechTranscriber` instance and no device I/O, so it's unit-testable directly; the
/// two `…OnThisDevice`/`device…` members are thin wrappers that read the ambient environment and
/// delegate straight to them.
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

    /// The locale Voice Entry support should be judged against: the language from
    /// `preferredLanguages`, the region from `current`.
    ///
    /// The language deliberately does *not* come from `current`. For an app with no localization
    /// matching the user's preferred language, `Locale.current` resolves to whichever language the
    /// app's UI fell back to (English, for Curatr today) while still carrying the user's real
    /// region — giving `en_DE` for a German speaker in Germany, which `isSupported` then rejects
    /// for the wrong reason. The region, by contrast, is correct in `current` and frequently absent
    /// from a preferred-language tag, which is often bare (`"de"` rather than `"de-DE"`).
    static func spokenLocale(preferredLanguages: [String], current: Locale) -> Locale {
        guard let preferred = preferredLanguages.first else { return current }
        let preferredLocale = Locale(identifier: preferred)
        guard let language = preferredLocale.language.languageCode?.identifier else { return current }
        guard let region = (preferredLocale.region ?? current.region)?.identifier else { return preferredLocale }
        return Locale(identifier: "\(language)_\(region)")
    }

    /// `spokenLocale` for the environment this device is actually running in.
    static var deviceSpokenLocale: Locale {
        spokenLocale(preferredLanguages: Locale.preferredLanguages, current: .current)
    }

    /// The gate itself, as the record control and the recorder both need it.
    static var isSupportedOnThisDevice: Bool {
        isSupported(deviceSpokenLocale)
    }
}
