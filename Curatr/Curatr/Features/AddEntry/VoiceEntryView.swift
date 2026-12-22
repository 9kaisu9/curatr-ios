import SwiftUI

/// The Voice Entry screen the Add Entry form's mic opens: one screen moving through ready →
/// recording → working → result, with the List's checklist (`VoiceEntryPrompt`) in place the whole
/// way, in one card — what to talk about before and while recording, dimmed while it works, then
/// ticked with what extraction filled, a Place it didn't get moving under "Add after". "Continue"
/// hands the merged Entry back to the form; "Add more" records again over it, filling what's still
/// missing (`EntryDraft.merging(voiceProposal:)`).
struct VoiceEntryView: View {
    let schema: SchemaDraft
    let writingStyle: WritingStyle
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    let extractor: EntryExtractor
    /// Records as soon as this opens, for someone who asked Siri or a shortcut to (#234).
    let recordsOnOpen: Bool
    let loadAllowance: () async -> VoiceEntryAllowance?
    let onContinue: (EntryDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var recorder = VoiceEntryRecorder()
    /// The form's Entry with every proposal so far merged over it.
    @State private var entry: EntryDraft
    /// The Entry as it stood before the recording now being worked on — what a follow-up sends as
    /// already filled, and what Retry re-merges onto.
    @State private var entryBeforeRecording: EntryDraft
    @State private var hasResult = false
    /// Whether any recording on this screen came back with written-up text: an "Add more" that adds
    /// none leaves what's already there just as written up.
    @State private var didWriteUpText = false
    /// What each recording on this screen was heard as, oldest first.
    @State private var transcripts: [String] = []
    /// How many checklist rows show their tick yet — counted up one by one as a result lands.
    @State private var revealedCount = 0
    @State private var allowance: VoiceEntryAllowance?
    @State private var isConfirmingDiscard = false
    @State private var revealTask: Task<Void, Never>?

    private let prompt: VoiceEntryPrompt

    init(
        schema: SchemaDraft,
        writingStyle: WritingStyle,
        entry: EntryDraft,
        allowance: VoiceEntryAllowance?,
        recordsOnOpen: Bool = false,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        extractor: EntryExtractor,
        loadAllowance: @escaping () async -> VoiceEntryAllowance?,
        onContinue: @escaping (EntryDraft) -> Void
    ) {
        self.schema = schema
        self.writingStyle = writingStyle
        self.transcriber = transcriber
        self.fallbackTranscriber = fallbackTranscriber
        self.extractor = extractor
        self.recordsOnOpen = recordsOnOpen
        self.loadAllowance = loadAllowance
        self.onContinue = onContinue
        self.prompt = VoiceEntryPrompt(schema: schema)
        _entry = State(initialValue: entry)
        _entryBeforeRecording = State(initialValue: entry)
        _allowance = State(initialValue: allowance)
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Voice Entry", onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    checklist
                    if showsResult {
                        resultNotes
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.section)
            }
            .curatrScrollEdgeLine()
            controls
                .frame(maxWidth: .infinity)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.large)
                .padding(.bottom, CuratrSpacing.section)
                .overlay(alignment: .top) {
                    Rectangle().fill(CuratrColor.border).frame(height: 1)
                }
        }
        .background(CuratrColor.background)
        .interactiveDismissDisabled(blocksDismissal)
        .task { if recordsOnOpen { await recordOnOpen() } }
        .sensoryFeedback(trigger: recorder.state) { old, new in
            if new == .recording { return .start }
            if old == .recording { return .stop }
            return nil
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: revealedCount) { _, new in
            new > 0 && tickedCount(upTo: new) > tickedCount(upTo: new - 1)
        }
        .onChange(of: recorder.elapsed) { _, elapsed in
            if VoiceEntryRecordingClock.hasReachedLimit(elapsed: elapsed) {
                stop()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                recorder.refreshMicrophonePermission()
            }
        }
        .curatrActionSheet(
            "Discard recording?",
            isPresented: $isConfirmingDiscard,
            actions: [
                CuratrDialogAction("Discard", role: .destructive) {
                    recorder.discardRecording()
                    if hasResult {
                        continueToForm()
                    } else {
                        dismiss()
                    }
                },
                .cancel("Keep Recording") { recorder.resumeRecording() },
            ]
        )
    }

    // MARK: Checklist

    private var checklist: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            checklistCard(toCover) { index, item in
                checklistRow(item, isRevealed: showsTicks && index < revealedCount)
            }
            if !addAfter.isEmpty {
                Text("Add after")
                    .curatrText(.caption)
                    .padding(.top, CuratrSpacing.small)
                checklistCard(addAfter) { _, item in
                    rowHeading(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(recorder.state == .processing ? 0.4 : 1)
        .animation(.easeInOut, value: recorder.state == .processing)
    }

    /// One card with a line between its rows, so a long Schema reads as one list.
    private func checklistCard<Row: View>(
        _ items: [VoiceEntryPrompt.Item],
        @ViewBuilder row: @escaping (Int, VoiceEntryPrompt.Item) -> Row
    ) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Rectangle().fill(CuratrColor.faint).frame(height: 1)
                    }
                    row(index, item)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Before any result, a row is the Field to talk about and what can be said for it; once one is
    /// back, it carries ✓ and the value filled, or ○ when nothing was.
    private func checklistRow(_ item: VoiceEntryPrompt.Item, isRevealed: Bool) -> some View {
        let value = isRevealed ? prompt.value(of: item, in: entry) : nil
        return HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.small) {
            if showsTicks {
                Image(systemName: value == nil ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(value == nil ? CuratrColor.secondaryText : CuratrColor.text)
                    .contentTransition(.symbolEffect(.replace))
            }
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                rowHeading(item)
                if let value {
                    Text(value)
                        .curatrText(.body)
                } else if let hint = item.hint {
                    Text(hint)
                        .curatrText(.secondary)
                } else if !item.options.isEmpty {
                    SpeakableOptions(names: item.options)
                }
            }
        }
    }

    /// The name with its Field Type across from it, or under it at the accessibility text sizes,
    /// where the two wouldn't fit side by side.
    private func rowHeading(_ item: VoiceEntryPrompt.Item) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: CuratrSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: CuratrSpacing.small))
        return layout {
            FieldLabel(text: item.name, isRequired: item.isRequired)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let type = item.type {
                FieldTypeTag(type: type)
            }
        }
    }

    /// Below the ticked checklist: the warning about names, then what was actually heard — the
    /// way to tell a wrong transcript from a wrong extraction.
    private var resultNotes: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Names may come out wrong — worth a check.")
                .curatrText(.secondary)
            if didWriteUpText {
                Text("Text was written up from what you said.")
                    .curatrText(.secondary)
            }
            DisclosureGroup {
                Text(transcripts.joined(separator: "\n\n"))
                    .curatrText(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, CuratrSpacing.small)
            } label: {
                Text("What I heard")
                    .curatrText(.control)
            }
            .tint(CuratrColor.text)
        }
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        switch recorder.state {
        case .ready:
            if hasResult {
                resultControls
            } else {
                readyControls
            }
        case .microphoneDenied:
            VStack(spacing: CuratrSpacing.medium) {
                Text("Curatr needs microphone access to record a Voice Entry.")
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                OpenSettingsButton()
            }
        case .recording:
            recordingControls
        case .processing:
            VStack(spacing: CuratrSpacing.medium) {
                ProgressView()
                Text(recorder.transcript.isEmpty ? "Working out what you said…" : "Filling in the Entry…")
                    .curatrText(.secondary)
            }
            .frame(minHeight: 120)
        case .failed(let message, let canRetryExtraction):
            VStack(spacing: CuratrSpacing.medium) {
                Text(message)
                    .curatrText(.secondary, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
                HStack(spacing: CuratrSpacing.medium) {
                    CuratrPillButton(title: "Cancel", filled: false, action: cancelFailure)
                    CuratrPillButton(title: "Retry", action: canRetryExtraction ? retryExtraction : record)
                }
            }
        }
    }

    private var readyControls: some View {
        VStack(spacing: CuratrSpacing.medium) {
            RoundRecordButton(systemName: "mic.fill", accessibilityLabel: "Start recording", action: record)
            if let allowance {
                Text(allowance.summary)
                    .curatrText(.caption)
            }
        }
    }

    private var recordingControls: some View {
        VStack(spacing: CuratrSpacing.medium) {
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
            RoundRecordButton(systemName: "stop.fill", accessibilityLabel: "Stop recording", action: stop)
        }
    }

    private var resultControls: some View {
        VStack(spacing: CuratrSpacing.medium) {
            CuratrPillButton(title: "Continue", fillWidth: true, action: continueToForm)
            CuratrPillButton(title: addMoreTitle, filled: false, fillWidth: true, action: record)
                .disabled(!canAddMore)
                .opacity(canAddMore ? 1 : 0.5)
        }
    }

    private var addMoreTitle: String {
        guard let allowance else { return "Add more" }
        return allowance.remaining > 0 ? "Add more · \(allowance.remaining) left" : "No Voice Entries left"
    }

    /// Unknown counts as yes, as on the form: the server refuses one with nothing left anyway.
    private var canAddMore: Bool {
        (allowance?.remaining ?? 1) > 0
    }

    // MARK: State

    /// The checklist's rows to tick: everything to talk about, and once a result is showing, less a
    /// Place it didn't get, which `addAfter` lists instead. An "Add more" recording asks for the
    /// Place again, since it may yet fill it.
    private var toCover: [VoiceEntryPrompt.Item] {
        showsResult ? prompt.toCover(after: entry) : prompt.toCover
    }

    private var addAfter: [VoiceEntryPrompt.Item] {
        showsResult ? prompt.addAfter(after: entry) : prompt.addAfter
    }

    private var showsResult: Bool {
        hasResult && recorder.state == .ready
    }

    /// Ticks show from the first result on — so a follow-up recording sees what's already hit —
    /// except over a failure, whose message stands in for them.
    private var showsTicks: Bool {
        guard hasResult else { return false }
        if case .failed = recorder.state { return false }
        return true
    }

    /// A swipe-down mustn't lose a recording, a result, or work in flight — those leave through
    /// the screen's own buttons (and Close, which asks before discarding a recording).
    private var blocksDismissal: Bool {
        recorder.state == .recording || recorder.state == .processing || hasResult
    }

    private func tickedCount(upTo count: Int) -> Int {
        toCover.prefix(count).filter { prompt.value(of: $0, in: entry) != nil }.count
    }

    // MARK: Actions

    /// Closing asks before throwing a recording away, waits out work in flight, and otherwise
    /// keeps whatever result is already here — that Voice Entry has been spent, so the form gets it.
    private func close() {
        switch recorder.state {
        case .recording:
            recorder.pauseRecording()
            isConfirmingDiscard = true
        case .processing:
            break
        default:
            if hasResult {
                onContinue(entry)
            }
            dismiss()
        }
    }

    /// After a failed follow-up, Cancel goes back to the result already here; with none, it closes.
    private func cancelFailure() {
        if hasResult {
            recorder.discardRecording()
        } else {
            dismiss()
        }
    }

    private func continueToForm() {
        onContinue(entry)
        dismiss()
    }

    /// Starts recording by itself. Siri can still be holding the microphone as Curatr comes forward, so
    /// this waits until it's in front, and a start that fails gets another go before the failure shows
    /// for long. A tap meanwhile takes over.
    private func recordOnOpen() async {
        while UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return }
        }
        guard recorder.state == .ready, !hasResult else { return }
        for _ in 0..<4 {
            await recorder.startRecording()
            guard case .failed = recorder.state else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, case .failed = recorder.state else { return }
        }
    }

    private func record() {
        revealTask?.cancel()
        revealedCount = prompt.toCover.count
        entryBeforeRecording = entry
        Task { await recorder.startRecording() }
    }

    /// Every recording sends what the Entry already holds — typed, or from an earlier recording —
    /// so extraction leaves it be unless the new words change it (`SupabaseEntryExtractor` omits it
    /// when there's nothing yet).
    private func stop() {
        guard recorder.state == .recording else { return }
        Task {
            let proposed = await recorder.stopRecording(
                schema: schema,
                alreadyFilled: entryBeforeRecording,
                writingStyle: writingStyle,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber,
                extractor: extractor
            )
            if let proposed { land(proposed) }
        }
    }

    private func retryExtraction() {
        Task {
            let proposed = await recorder.retryExtraction(
                schema: schema,
                alreadyFilled: entryBeforeRecording,
                writingStyle: writingStyle,
                extractor: extractor
            )
            if let proposed { land(proposed) }
        }
    }

    /// Merges `proposed` in and keeps what was heard, then ticks the checklist one row at a time
    /// while the allowance re-reads alongside.
    private func land(_ proposed: EntryDraft) {
        entry = entryBeforeRecording.merging(voiceProposal: proposed)
        didWriteUpText = didWriteUpText || prompt.wroteUpText(in: proposed, style: writingStyle)
        transcripts.append(recorder.transcript)
        revealedCount = 0
        hasResult = true
        Task { allowance = await loadAllowance() }
        revealTask = Task {
            for index in toCover.indices {
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled else { return }
                withAnimation(.snappy) { revealedCount = index + 1 }
            }
        }
    }
}

/// A Field's Type on a checklist row: its icon and its word from the Schema builder.
private struct FieldTypeTag: View {
    let type: FieldType

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Image(systemName: type.systemImage)
                .font(.caption2)
                .accessibilityHidden(true)
            Text(type.pillLabel)
                .curatrFont(.caption)
        }
        .foregroundStyle(CuratrColor.secondaryText)
        .fixedSize()
    }
}

/// A select Field's Options, all of them, since hiding any would leave someone unsure what they can
/// say. They can't be tapped, so unlike the builder's chips they have a fill and no border.
private struct SpeakableOptions: View {
    let names: [String]

    var body: some View {
        ChipFlowLayout(spacing: CuratrSpacing.xs) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .curatrText(.secondary, color: CuratrColor.text)
                    .padding(.horizontal, CuratrSpacing.small)
                    .padding(.vertical, CuratrSpacing.xs)
                    .curatrShape(.pill, fill: CuratrColor.tintedSurface, border: nil)
            }
        }
        .padding(.top, CuratrSpacing.xs)
    }
}

/// The big round record/stop control — Voice Entry's, and Describe a List's (#245).
struct RoundRecordButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(CuratrColor.onMainAction)
                .frame(width: 80, height: 80)
                .curatrShape(.iconButton, fill: CuratrColor.mainAction, border: CuratrColor.buttonBorder, elevation: .pressable)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// The live waveform: one bar per level sample, newest on the right, so speech scrolls in from the
/// right and silence draws flat. Voice Entry's, and Describe a List's (#245).
struct VoiceLevelBars: View {
    let levels: [Double]

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 3
            let barWidth = max((geometry.size.width - spacing * CGFloat(levels.count - 1)) / CGFloat(levels.count), 1)
            HStack(alignment: .center, spacing: spacing) {
                ForEach(levels.indices, id: \.self) { index in
                    // A waveform's bars, rounded whatever the look: a picture of the sound, not a control.
                    Capsule()
                        .fill(CuratrColor.text)
                        .frame(width: barWidth, height: max(4, geometry.size.height * levels[index]))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .animation(.linear(duration: 0.06), value: levels)
        }
        .accessibilityHidden(true)
    }
}
