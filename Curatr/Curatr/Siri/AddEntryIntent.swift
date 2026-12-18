import AppIntents
import SwiftUI

/// Adds an Entry to a List from Siri or Shortcuts, without opening the app (#234): a Voice Entry like
/// any other, with the same consent, charge and Writing Style, confirmed on a card before it's saved.
///
/// This only asks, shows and opens. What's filled, missing and offered next is `SiriVoiceEntry`'s, and
/// whether it can start at all `SiriVoiceEntryStart`'s. Verified by running it, never by unit test.
struct AddEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Entry"
    static let description = IntentDescription("Say an Entry and add it to one of your Lists.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    /// A List's Fields and its Entries are as private as the app, so the phone is unlocked first.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    /// Optional, so the reason Siri can't go on is said before it asks which List.
    @Parameter(title: "List", requestValueDialog: "Which List?")
    var list: ListEntity?

    /// What's said, asked for while running. It has to be in the summary: Shortcuts never asks for a
    /// parameter it hides. A shortcut that fills it in is taken at its word, and still confirmed.
    @Parameter(title: "Entry", description: "What you'd say. Leave it empty to be asked.")
    var spoken: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add an Entry to \(\.$list)") {
            \.$spoken
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Offline, restoring a session can wait on the network, so it isn't asked for.
        let isOnline = await NetworkAvailability.isAvailable()
        let backend = isOnline ? await AppSession.shared.siriBackend() : nil
        let lists: EditableLists
        switch await SiriVoiceEntryStart.check(isOnline: isOnline, backend: backend) {
        case let .ready(ready): lists = ready
        case let .blocked(block): return try await explain(block)
        }
        guard let backend, let list = try await chosenList(from: lists) else { return try await explain(.unreachable) }

        var entry: SiriVoiceEntry
        do {
            entry = try await backend.startEntry(on: list)
        } catch {
            return .result(dialog: "\(error.localizedDescription)")
        }
        let said = try await firstSaid(for: entry)
        do {
            try await entry.hear(said)
        } catch {
            // Nothing is filled, so there's nothing to go on with. Out of Voice Entries after all
            // says so as it would have at the start, with the way to more.
            if case let .blocked(block) = await SiriVoiceEntryStart.check(isOnline: isOnline, backend: backend) {
                return try await explain(block)
            }
            return .result(dialog: "\(error.localizedDescription)")
        }
        return try await finish(&entry)
    }

    /// What the Entry is, after showing what the List asks for.
    @MainActor
    private func firstSaid(for entry: SiriVoiceEntry) async throws -> String {
        if let spoken, !spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return spoken }
        // Siri can't show a card while it listens, so the Fields come first, on a step of their own.
        try await requestConfirmation(
            actionName: .custom(
                acceptLabel: "Speak", acceptAlternatives: ["Ready", "Yes", "OK"],
                denyLabel: "Cancel", denyAlternatives: ["No"]
            ),
            dialog: "Here's what \(entry.list.details.name) asks for. Ready?"
        ) {
            SiriEntryCard(entry: entry, hasResult: false)
        }
        return try await say("What's the Entry?")
    }

    /// Shows the Entry as filled and lets the user save, add what's missing, finish in Curatr or
    /// cancel — until one of those ends it.
    @MainActor
    private func finish(_ entry: inout SiriVoiceEntry) async throws -> IntentResultContainer<Never, Never, Never, IntentDialog> {
        while true {
            let choices = entry.choices
            let card = SiriEntryCard(entry: entry, hasResult: true)
            let picked = try await requestChoice(between: choices.map(\.option), dialog: question(for: entry), view: card)
            switch choices.first(where: { $0.option == picked }) ?? .cancel {
            case .save:
                if await entry.save() {
                    return .result(dialog: "Added \(entry.entry.trimmedName) to \(entry.list.details.name).")
                }
            case .sayMore:
                try await entry.hear(say("What should I add for \(entry.missingSayable.formatted(.list(type: .and)))?"))
            case .finishInCuratr:
                throw opening(.addEntry(entry.list, entry.entry))
            case .cancel:
                return .result(dialog: "Nothing was saved.")
            }
        }
    }

    private func question(for entry: SiriVoiceEntry) -> IntentDialog {
        let question = entry.missing.isEmpty
            ? "Save it?"
            : "It still needs \(entry.missing.formatted(.list(type: .and)))."
        return "\([entry.notice, question].compactMap { $0 }.joined(separator: " "))"
    }

    private func say(_ dialog: IntentDialog) async throws -> String {
        // Or the last answer would be waiting in the field when Shortcuts asks the next question.
        spoken = nil
        return try await $spoken.requestValue(dialog)
    }

    /// The List named, as long as it's still one the Account can add to; otherwise whichever the user
    /// picks from those that are.
    @MainActor
    private func chosenList(from lists: EditableLists) async throws -> ListSummary? {
        if let list, let named = lists.all.first(where: { $0.id.rawValue == list.id }) { return named }
        if lists.all.count == 1, list == nil { return lists.all[0] }
        let picked = try await $list.requestDisambiguation(among: lists.all.map(ListEntity.init), dialog: "Which List?")
        return lists.all.first { $0.id.rawValue == picked.id }
    }

    /// Says why this can't go on and, where Curatr can put it right, offers to open it there.
    @MainActor
    private func explain(_ block: SiriVoiceEntryBlock) async throws -> IntentResultContainer<Never, Never, Never, IntentDialog> {
        let reason = block.reason()
        guard let opening = block.opening else { return .result(dialog: "\(reason)") }
        try await requestConfirmation(
            actionName: .custom(
                acceptLabel: "Open Curatr", acceptAlternatives: ["Open", "Yes", "OK"],
                denyLabel: "Not Now", denyAlternatives: ["No", "Cancel"]
            ),
            dialog: "\(reason)"
        )
        throw self.opening(opening)
    }

    /// Ends this by opening Curatr on `opening`. Thrown rather than returned, as a result would put
    /// Siri's banner over the top of the screen it opened.
    @MainActor
    private func opening(_ opening: SiriOpening) -> Error {
        AppSession.shared.siriOpening = opening
        return needsToContinueInForegroundError(alwaysConfirm: false)
    }
}

private extension SiriVoiceEntry.Choice {
    var option: IntentChoiceOption {
        switch self {
        case .save: IntentChoiceOption(title: "Save")
        case .sayMore: IntentChoiceOption(title: "Add more")
        case .finishInCuratr: IntentChoiceOption(title: "Finish in Curatr")
        case .cancel: .cancel
        }
    }
}

/// The List's Voice Entry checklist as Siri shows it: what to talk about, then what was heard.
private struct SiriEntryCard: View {
    let entry: SiriVoiceEntry
    let hasResult: Bool

    var body: some View {
        let prompt = VoiceEntryPrompt(schema: entry.schema)
        let toCover = hasResult ? prompt.toCover(after: entry.entry) : prompt.toCover
        VoiceEntryChecklist(
            prompt: prompt,
            entry: entry.entry,
            toCover: toCover,
            addAfter: hasResult ? prompt.addAfter(after: entry.entry) : prompt.addAfter,
            tickedCount: hasResult ? toCover.count : nil,
            showsAddressAndFavorite: true
        )
        .padding()
    }
}
