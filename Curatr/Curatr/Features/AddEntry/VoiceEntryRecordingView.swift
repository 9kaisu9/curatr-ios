import SwiftUI

/// The recording screen a tap on Add Entry's record control opens: sets expectations up front
/// (#17's acceptance criteria), shows the download/recording/processing states `VoiceEntryRecorder`
/// exposes, and on a successful proposal hands the resulting `EntryDraft` back to the form along
/// with the transcript that produced it, so the form can keep it visible for comparison.
struct VoiceEntryRecordingView: View {
    var recorder: VoiceEntryRecorder
    let schema: SchemaDraft
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    let extractor: EntryExtractor
    let onProposed: (EntryDraft, String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: CuratrSpacing.large) {
            Text("Speak clearly. Names may come out wrong — worth double-checking after.")
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
            Spacer()
            content
            Spacer()
        }
        .background(CuratrColor.background)
        .task { await recorder.startRecording() }
    }

    @ViewBuilder
    private var content: some View {
        switch recorder.state {
        case .idle:
            ProgressView()
        case .recording:
            VStack(spacing: CuratrSpacing.large) {
                promptView
                Text("Listening…")
                    .curatrText(.body)
                CuratrPillButton(title: "Stop", action: stop)
            }
            .padding(.bottom, CuratrSpacing.section)
        case .processing:
            VStack(spacing: CuratrSpacing.medium) {
                if !recorder.transcript.isEmpty {
                    transcriptView
                }
                ProgressView()
                Text(recorder.transcript.isEmpty ? "Working out what you said…" : "Filling in the Entry…")
                    .curatrText(.secondary)
            }
        case .failed(let message, let canRetryExtraction):
            VStack(spacing: CuratrSpacing.medium) {
                if !recorder.transcript.isEmpty {
                    transcriptView
                }
                Text(message)
                    .curatrText(.secondary, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                HStack(spacing: CuratrSpacing.medium) {
                    CuratrPillButton(title: "Cancel", filled: false, action: { dismiss() })
                    CuratrPillButton(title: "Retry", action: canRetryExtraction ? retryExtraction : restart)
                }
            }
        }
    }

    /// The List's Fields to talk about (#131), so nobody has to remember the Schema mid-recording.
    /// Sits at its natural height when it fits, keeping the screen centred; scrolls within whatever
    /// height is left once it doesn't, so Stop below it stays reachable on a long Schema.
    private var promptView: some View {
        ViewThatFits(in: .vertical) {
            promptList
            ScrollView { promptList }
        }
    }

    private var promptList: some View {
        let prompt = VoiceEntryPrompt(schema: schema)
        return VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            ForEach(Array(prompt.toCover.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    FieldLabel(text: item.name, isRequired: item.isRequired)
                    if let hint = item.hint {
                        Text(hint)
                            .curatrText(.secondary)
                    }
                }
            }
            if !prompt.addAfter.isEmpty {
                Text("Add after")
                    .curatrText(.caption)
                ForEach(Array(prompt.addAfter.enumerated()), id: \.offset) { _, item in
                    FieldLabel(text: item.name, isRequired: item.isRequired)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
    }

    /// What `SupabaseTranscriber` (or the on-device fallback) actually heard — shown as soon as it's
    /// available, before extraction even finishes, so a wrong transcript is visible immediately
    /// rather than only inferable from a wrong field later.
    private var transcriptView: some View {
        ScrollView {
            Text(recorder.transcript)
                .curatrText(.body)
        }
        .frame(maxHeight: 160)
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
    }

    private func stop() {
        Task {
            let proposed = await recorder.stopRecording(
                schema: schema,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber,
                extractor: extractor
            )
            if let proposed {
                onProposed(proposed, recorder.transcript)
                dismiss()
            }
        }
    }

    private func retryExtraction() {
        Task {
            if let proposed = await recorder.retryExtraction(schema: schema, extractor: extractor) {
                onProposed(proposed, recorder.transcript)
                dismiss()
            }
        }
    }

    private func restart() {
        Task { await recorder.startRecording() }
    }
}
