import Foundation

/// What Siri says, looked up in `Siri.xcstrings`: a table of its own, so translating it never turns
/// part of the app's own English screens into another language. Kept as resources rather than
/// strings, so they're put in Siri's language when shown. The phrases that start it are in
/// `AppShortcuts.xcstrings`, which Apple fixes the name of.
enum SiriText {
    static func text(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, table: "Siri")
    }

    /// What went wrong, in Siri's words for what it can meet, else as the app says it.
    static func text(for error: Error) -> LocalizedStringResource {
        if let error = error as? EntryExtractorError {
            switch error {
            case .quotaExhausted: return text("You're out of Voice Entries for now. Try typing this one instead.")
            case .extractionFailed: return text("Couldn't process your Voice Entry. Check your connection and try again.")
            }
        }
        switch (error as? EntryRepositoryError, error as? SchemaRepositoryError) {
        case (.entryCapReached, _): return text("This List is full.")
        case (.saveFailed, _): return text("Couldn't save this Entry. Check your connection and try again.")
        case (_, .listNotFound): return text("That List no longer exists.")
        case (_, .loadFailed): return text("Couldn't load this List. Check your connection and try again.")
        default: return "\(error.localizedDescription)"
        }
    }
}
