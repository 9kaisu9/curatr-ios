import Foundation

/// What Siri says, looked up in `Siri.xcstrings`: a table of its own, so translating it never turns
/// part of the app's own English screens into another language. Kept as resources rather than
/// strings, so they're put in Siri's language when shown. The phrases that start it are in
/// `AppShortcuts.xcstrings`, which Apple fixes the name of.
enum SiriText {
    static let unreachable = text("Curatr can't be reached right now, so check your connection and try again.")
    static let noLists = text("You don't have a List you can add to yet.")
    static let whichList = text("Which List?")
    static let nothingAdded = text("Nothing was added.")
    static let voiceEntry = text("Voice Entry")
    static let typeEntry = text("Type an Entry")

    static func howToAdd(to list: String) -> LocalizedStringResource {
        text("Here's what \(list) asks for. How do you want to add it?")
    }

    static func text(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, table: "Siri")
    }
}
