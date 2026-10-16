import SwiftUI

/// The screen a tap on Add Entry's mic shows until the Account has allowed Voice Entry, per Apple
/// Guideline 5.1.2(i) (#18 item 6): names both the transcription and extraction providers
/// explicitly and gates the very first recording this Account would ever send. Accepting or
/// declining is handed back to `AddEntryView`, which persists the decision via
/// `VoiceEntryConsentStore`; once allowed it never shows again, while "Not now" lets the next tap
/// on the mic ask again.
struct VoiceEntryConsentView: View {
    var onDecision: (Bool) -> Void

    var body: some View {
        VStack(spacing: CuratrSpacing.section) {
            Spacer()
            VStack(spacing: CuratrSpacing.small) {
                Text("Voice Entry")
                    .curatrText(.modalTitle)
                Text(
                    "To turn what you say into an Entry, your recording is sent to AssemblyAI to make " +
                    "a transcript, then that transcript is sent to Anthropic's Claude. Nothing else " +
                    "about you or your Lists is shared."
                )
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            VStack(spacing: CuratrSpacing.medium) {
                CuratrPillButton(title: "Allow Voice Entry", fillWidth: true, action: { onDecision(true) })
                CuratrPillButton(title: "Not now", filled: false, fillWidth: true, action: { onDecision(false) })
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
    }
}
