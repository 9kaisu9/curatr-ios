import SwiftUI

/// What Describe a List needs (#245): something to propose a List from a description, the
/// transcribers for one that's spoken — free, limited by the day's List Proposals, never kept — and
/// the one consent it shares with Voice Entry.
struct ListProposalAccess: Sendable {
    let proposer: ListProposer
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    /// Whether the Account accepted the consent as worded now. An acceptance of the older, Voice
    /// Entry-only wording doesn't count here, so it's asked again.
    let isConsented: @Sendable () async throws -> Bool
    let recordConsent: @Sendable (_ accepted: Bool) async throws -> Void

    init(
        proposer: ListProposer,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        consentStore: VoiceEntryConsentStore,
        accountID: AccountID
    ) {
        self.proposer = proposer
        self.transcriber = transcriber
        self.fallbackTranscriber = fallbackTranscriber
        isConsented = { try await consentStore.coversListProposals(for: accountID) }
        recordConsent = { accepted in
            // "Not Now" here leaves an earlier yes to the old, Voice Entry-only wording standing:
            // declining Describe a List must not turn Voice Entry off. Only Profile withdraws it.
            if !accepted, try await consentStore.status(for: accountID) == .accepted { return }
            try await consentStore.recordDecision(accepted ? .accepted : .declined, for: accountID)
        }
    }

    /// What a preview sees: fakes throughout, never consented.
    static let none = ListProposalAccess(
        proposer: FakeListProposer(),
        transcriber: FakeTranscriber(),
        fallbackTranscriber: FakeTranscriber(),
        consentStore: FakeVoiceEntryConsentStore(),
        accountID: AccountID(rawValue: UUID())
    )
}

extension EnvironmentValues {
    @Entry var listProposals: ListProposalAccess = .none
}

/// Describe a List (#245): the user says or types the idea once, and AI proposes a List to fill in
/// Create List. There's no back-and-forth: describing again replaces the proposal. `text` belongs
/// to Create List, so a description that didn't work is still here the next time. `onResult` runs
/// with the proposal or why there's none; the sheet closes either way.
struct DescribeListView: View {
    @Binding var text: String
    let onClose: () -> Void
    let onResult: (Result<ListProposal, ListProposerError>) -> Void

    @Environment(\.listProposals) private var listProposals
    @State private var recorder = VoiceEntryRecorder()
    @State private var isProposing = false
    @FocusState private var isTextFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Describe a List", onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Say or type what the List is for. AI fills in Create List, and you can change all of it before saving.")
                        .curatrText(.secondary)
                    TextField("e.g. Ramen shops I've tried, with the broth and how long the queue was", text: $text, axis: .vertical)
                        .curatrText(.body)
                        .lineLimit(4...10)
                        .curatrTextArea()
                        .focused($isTextFocused)
                        .disabled(isBusy)
                        .accessibilityIdentifier("describe-list-text")
                    speakRow
                    CuratrPillButton(title: isProposing ? "Proposing…" : "Propose a List", fillWidth: true, action: proposeTyped)
                        .disabled(isBusy || trimmedText.isEmpty)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .interactiveDismissDisabled(isBusy)
    }

    @ViewBuilder
    private var speakRow: some View {
        switch recorder.state {
        case .recording:
            CuratrPillButton(title: "Stop and Propose", filled: false, fillWidth: true, action: stopAndPropose)
        case .processing:
            HStack(spacing: CuratrSpacing.small) {
                ProgressView()
                Text("Listening back…").curatrText(.secondary)
            }
        case .microphoneDenied:
            Text("Curatr can't use the microphone. Allow it in Settings, or type instead.")
                .curatrText(.caption)
        case .failed(let message, _):
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text(message).curatrText(.caption, color: CuratrColor.error)
                speakButton
            }
        case .ready:
            speakButton
        }
    }

    private var speakButton: some View {
        Button {
            isTextFocused = false
            Task { await recorder.startRecording() }
        } label: {
            Label("Speak Instead", systemImage: "mic")
                .curatrText(.control)
        }
        .buttonStyle(.curatr)
        .disabled(isBusy)
    }

    private var isBusy: Bool {
        isProposing || recorder.state == .recording || recorder.state == .processing
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func close() {
        recorder.discardRecording()
        onClose()
    }

    private func proposeTyped() {
        isTextFocused = false
        propose(trimmedText)
    }

    private func stopAndPropose() {
        Task {
            guard let transcript = await recorder.stopAndTranscribe(
                transcriber: listProposals.transcriber,
                fallbackTranscriber: listProposals.fallbackTranscriber
            ) else {
                // The recorder's own failure says why (the day's limit, the connection), with the
                // box still there to type in instead.
                return
            }
            // What was said stays in the box, like a typed description, if no proposal comes back.
            text = transcript
            let description = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !description.isEmpty else {
                onResult(.failure(.failed))
                return
            }
            propose(description)
        }
    }

    private func propose(_ description: String) {
        guard !description.isEmpty else { return }
        isProposing = true
        Task {
            defer { isProposing = false }
            do {
                onResult(.success(try await listProposals.proposer.propose(description: description)))
            } catch {
                onResult(.failure(ListProposerError.classify(error)))
            }
        }
    }
}
