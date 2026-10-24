import SwiftUI

/// The screen a tap on Add Entry's mic shows until the Account has allowed Voice Entry, per Apple
/// Guideline 5.1.2(i) (#18 item 6): names both the transcription and extraction providers
/// explicitly and gates the very first recording this Account would ever send. Accepting or
/// declining is handed back to `AddEntryView`, which persists the decision via
/// `VoiceEntryConsentStore`; once allowed it doesn't show again unless the Account turns Voice Entry
/// off from its Profile, while "Not Now" lets the next tap on the mic ask again. Neither answer is
/// the bigger button.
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
                    "about you or your Lists is shared. You can turn this off any time from your Profile."
                )
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            VStack(spacing: CuratrSpacing.medium) {
                // Equal weight: saying no must be as easy and as prominent as saying yes (Children's
                // code standard 13; #194).
                CuratrPillButton(title: "Allow Voice Entry", filled: false, fillWidth: true, action: { onDecision(true) })
                CuratrPillButton(title: "Not Now", filled: false, fillWidth: true, action: { onDecision(false) })
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
    }
}
