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
            do {
                if !accepted, try await consentStore.status(for: accountID) == .accepted { return }
            } catch {
                throw VoiceEntryConsentError.notSaved
            }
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
    @Environment(\.scenePhase) private var scenePhase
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
                    if recorder.state != .recording && recorder.state != .processing {
                        CuratrPillButton(title: isProposing ? "Proposing…" : "Propose a List", fillWidth: true, action: proposeTyped)
                            .disabled(isBusy || trimmedText.isEmpty)
                    }
                    speakSection
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .interactiveDismissDisabled(isBusy)
        // The same feel as a Voice Entry: a tap as recording starts and as it stops.
        .sensoryFeedback(trigger: recorder.state) { old, new in
            if new == .recording { return .start }
            if old == .recording { return .stop }
            return nil
        }
        // And the same two-minute limit, stopping and proposing what was said.
        .onChange(of: recorder.elapsed) { _, elapsed in
            if VoiceEntryRecordingClock.hasReachedLimit(elapsed: elapsed), recorder.state == .recording {
                stopAndPropose()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { recorder.refreshMicrophonePermission() }
        }
    }

    /// Speaking, drawn as a Voice Entry is: the round record button, then while recording the live
    /// waveform, the time, and the round stop button, which proposes what was said.
    @ViewBuilder
    private var speakSection: some View {
        VStack(spacing: CuratrSpacing.medium) {
            switch recorder.state {
            case .ready:
                Text("Or say it")
                    .curatrText(.secondary)
                RoundRecordButton(systemName: "mic.fill", accessibilityLabel: "Start recording", action: startRecording)
                    .disabled(isProposing)
            case .recording:
                VoiceLevelBars(levels: recorder.levels)
                    .frame(height: 48)
                Group {
                    if let countdown = VoiceEntryRecordingClock.countdown(elapsed: recorder.elapsed) {
                        Text("Stopping in \(countdown)")
                            .curatrText(.control, color: CuratrColor.error)
                    } else {
                        Text(VoiceEntryRecordingClock.elapsedText(recorder.elapsed))
                            .curatrText(.control)
                    }
                }
                .monospacedDigit()
                RoundRecordButton(systemName: "stop.fill", accessibilityLabel: "Stop recording and propose a List", action: stopAndPropose)
                Text("Tap stop when you're done, and AI proposes your List.")
                    .curatrText(.caption)
                    .multilineTextAlignment(.center)
            case .processing:
                ProgressView()
                Text(isProposing ? "Proposing a List…" : "Working out what you said…")
                    .curatrText(.secondary)
            case .microphoneDenied:
                Text("Curatr needs microphone access to hear your idea. Allow it in Settings, or type instead.")
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                OpenSettingsButton()
            case .failed:
                Text(speakingFailureMessage)
                    .curatrText(.secondary, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
                RoundRecordButton(systemName: "mic.fill", accessibilityLabel: "Record again", action: startRecording)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, CuratrSpacing.medium)
    }

    /// Voice Entry's own messages name Voice Entry; here only the day's limit and a lost connection
    /// keep their words.
    private var speakingFailureMessage: String {
        switch recorder.transcriptionError {
        case let .dailyLimitReached(limit):
            return ListProposerError.dailyLimitReached(limit: limit).localizedDescription
        case .networkUnavailable:
            return TranscriberError.networkUnavailable.localizedDescription
        default:
            break
        }
        return "Couldn't make out what you said. Try again, or type it instead."
    }

    private func startRecording() {
        isTextFocused = false
        Task { await recorder.startRecording() }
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
