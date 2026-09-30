import SwiftUI

/// The recording screen a tap on Add Entry's record control opens: sets expectations up front
/// (#17's acceptance criteria), shows the download/recording/processing states `VoiceEntryRecorder`
/// exposes, and on a successful proposal hands the resulting `EntryDraft` back to the form.
struct VoiceEntryRecordingView: View {
    var recorder: VoiceEntryRecorder
    let schema: SchemaDraft
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    let extractor: EntryExtractor
    let onProposed: (EntryDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: CuratrSpacing.large) {
            Text("Speak clearly. Names may come out wrong — worth double-checking after.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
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
                Text("Listening…")
                    .font(.muli(16))
                    .foregroundStyle(CuratrColor.black)
                CuratrPillButton(title: "Stop", action: stop)
            }
        case .processing:
            VStack(spacing: CuratrSpacing.small) {
                ProgressView()
                Text("Working out what you said…")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
            }
        case .failed(let message, let canRetryExtraction):
            VStack(spacing: CuratrSpacing.medium) {
                Text(message)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.error)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                HStack(spacing: CuratrSpacing.medium) {
                    CuratrPillButton(title: "Cancel", filled: false, action: { dismiss() })
                    CuratrPillButton(title: "Retry", action: canRetryExtraction ? retryExtraction : restart)
                }
            }
        }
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
                onProposed(proposed)
                dismiss()
            }
        }
    }

    private func retryExtraction() {
        Task {
            if let proposed = await recorder.retryExtraction(schema: schema, extractor: extractor) {
                onProposed(proposed)
                dismiss()
            }
        }
    }

    private func restart() {
        Task { await recorder.startRecording() }
    }
}
