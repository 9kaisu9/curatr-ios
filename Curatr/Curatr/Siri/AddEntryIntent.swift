import AppIntents
import SwiftUI

/// Adds an Entry from Siri, Shortcuts or the Action button (#234): finds the List, shows what it asks
/// for, and opens Curatr on Voice Entry or on Add Entry's form, whichever the user picks.
///
/// Siri never takes the Entry itself: it stops listening mid-sentence ("Rating
/// 8.5" arrived as "Rating 8"), and can't show the List's Fields while it listens. Curatr's own
/// recording ends when the user says so, with the Fields in view. Whatever stands in the way there —
/// signed out, no consent, no Voice Entries left — is the app's to say, as when the mic is tapped.
struct AddEntryIntent: AppIntent {
    static let title = LocalizedStringResource("Add Entry", table: "Siri")
    static let description = IntentDescription(LocalizedStringResource("Speak or type an Entry for one of your Lists in Curatr.", table: "Siri"))
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    /// The Lists' names are as private as the app, so the phone is unlocked before asking which.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    /// Optional, so nobody is asked which List when there's only one, or none.
    @Parameter(title: LocalizedStringResource("List", table: "Siri"))
    var list: ListEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add an Entry to \(\.$list)", table: "Siri")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // First, as offline, restoring a session can wait on the network.
        guard await NetworkAvailability.isAvailable() else { return .result(dialog: IntentDialog(SiriText.unreachable)) }
        let editable: EditableLists?
        do {
            editable = try await AppSession.shared.editableLists()
        } catch {
            return .result(dialog: IntentDialog(SiriText.unreachable))
        }
        // Signed out: Curatr opens on sign-in.
        guard let editable else { throw opening(nil) }
        guard !editable.all.isEmpty else { return .result(dialog: IntentDialog(SiriText.noLists)) }
        guard let list = try await chosenList(from: editable), let schema = try? await AppSession.shared.schema(of: list)
        else { return .result(dialog: IntentDialog(SiriText.unreachable)) }

        let voice = IntentChoiceOption(title: SiriText.voiceEntry)
        let typing = IntentChoiceOption(title: SiriText.typeEntry)
        let picked = try await requestChoice(
            between: [voice, typing, .cancel],
            dialog: IntentDialog(SiriText.howToAdd(to: list.details.name)),
            view: FieldsCard(schema: schema)
        )
        switch picked {
        case voice: throw opening(ListRoute(list: list, opening: .speakingEntry))
        case typing: throw opening(ListRoute(list: list, opening: .addingEntry))
        default: return .result(dialog: IntentDialog(SiriText.nothingAdded))
        }
    }

    @MainActor
    private func chosenList(from editable: EditableLists) async throws -> ListSummary? {
        if let list = editable.toOpen(named: list?.id) { return list }
        let picked = try await $list.requestDisambiguation(
            among: editable.all.map(ListEntity.init), dialog: IntentDialog(SiriText.whichList)
        )
        return editable.toOpen(named: picked.id)
    }

    /// Ends this by opening Curatr on `route`, or wherever it opens with none. Thrown rather than
    /// returned, as a result would put Siri's banner over the top of the screen it opened.
    @MainActor
    private func opening(_ route: ListRoute?) -> Error {
        AppSession.shared.routeFromSiri = route
        return needsToContinueInForegroundError(alwaysConfirm: false)
    }
}

/// The List's Voice Entry checklist as Siri shows it: what an Entry there asks for.
private struct FieldsCard: View {
    let schema: SchemaDraft

    var body: some View {
        let prompt = VoiceEntryPrompt(schema: schema)
        VoiceEntryChecklist(
            prompt: prompt, entry: EntryDraft(schema: schema), toCover: prompt.toCover, addAfter: prompt.addAfter, tickedCount: nil
        )
        .padding()
    }
}
