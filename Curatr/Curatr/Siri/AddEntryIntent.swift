import AppIntents

/// Opens Curatr recording a Voice Entry for a List, from Siri, Shortcuts or the Action button (#234).
///
/// Siri only finds the List. It never takes the Entry itself: it stops listening mid-sentence ("Rating
/// 8.5" arrived as "Rating 8"), and can't show the List's Fields while it listens. Curatr's own
/// recording ends when the user says so, with the Fields in view. Whatever stands in the way there —
/// signed out, no consent, no Voice Entries left — is the app's to say, as when the mic is tapped.
struct AddEntryIntent: AppIntent {
    static let title = LocalizedStringResource("Add Entry", table: "Siri")
    static let description = IntentDescription(LocalizedStringResource("Opens Curatr on the microphone, ready for an Entry in one of your Lists.", table: "Siri"))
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
        if let list = editable.toOpen(named: list?.id) { throw opening(list) }
        let picked = try await $list.requestDisambiguation(
            among: editable.all.map(ListEntity.init), dialog: IntentDialog(SiriText.whichList)
        )
        throw opening(editable.toOpen(named: picked.id))
    }

    /// Ends this by opening Curatr, recording for `list`. Thrown rather than returned, as a result would
    /// put Siri's banner over the top of the screen it opened.
    @MainActor
    private func opening(_ list: ListSummary?) -> Error {
        AppSession.shared.listToRecordFor = list
        return needsToContinueInForegroundError(alwaysConfirm: false)
    }
}
