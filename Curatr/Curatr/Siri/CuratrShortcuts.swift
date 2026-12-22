import AppIntents

/// The phrases Siri knows Curatr by, with nothing to set up. A phrase can name the List but not carry
/// the Entry: Siri takes only values it already knows there. Every phrase has to have the app's name,
/// which Siri also hears as `INAlternativeAppNames`; other languages' are in `AppShortcuts.xcstrings`,
/// where a language may have more of them than here.
struct CuratrShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddEntryIntent(),
            phrases: [
                "Add to \(\.$list) in \(.applicationName)",
                "Add an Entry to \(\.$list) in \(.applicationName)",
                "Add an Entry in \(.applicationName)",
                "Add to \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource("Add Entry", table: "Siri"),
            systemImageName: "plus"
        )
    }
}
