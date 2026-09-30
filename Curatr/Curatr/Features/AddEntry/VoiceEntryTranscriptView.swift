import SwiftUI

/// What the Add Entry form's record control opens instead of a fresh recording, once a Voice
/// Entry has already completed once for this Entry: the transcript behind the proposed fields,
/// tucked one tap away rather than sitting inline on the form — the checkpoint that tells a wrong
/// transcript (this text is already wrong) apart from a wrong extraction (this text is right, but
/// a field on the form isn't), without cluttering the form itself. "Record Again" re-opens
/// `VoiceEntryRecordingView` in its place, replacing both the transcript and the proposed fields.
struct VoiceEntryTranscriptView: View {
    let transcript: String
    var onRecordAgain: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: CuratrSpacing.large) {
            Text("Voice Entry Transcript")
                .font(.muli(20, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.top, CuratrSpacing.section)
            ScrollView {
                Text(transcript)
                    .font(.muli(16))
                    .foregroundStyle(CuratrColor.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            Spacer()
            VStack(spacing: CuratrSpacing.medium) {
                CuratrPillButton(title: "Record Again", fillWidth: true, action: onRecordAgain)
                CuratrPillButton(title: "Close", filled: false, fillWidth: true, action: { dismiss() })
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.bottom, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
    }
}
