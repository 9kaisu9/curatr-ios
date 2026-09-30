import SwiftUI

/// The one-time screen Add Entry shows before the record control is ever offered for an Account,
/// per Apple Guideline 5.1.2(i) (#18 item 6): names both the transcription and extraction providers
/// explicitly and gates the very first recording this Account would ever send. Accepting or
/// declining is handed back to `AddEntryView`, which persists the decision via
/// `VoiceEntryConsentStore` and never presents this screen again for the deciding Account.
struct VoiceEntryConsentView: View {
    var onDecision: (Bool) -> Void

    var body: some View {
        VStack(spacing: CuratrSpacing.section) {
            Spacer()
            VStack(spacing: CuratrSpacing.small) {
                Text("Voice Entry")
                    .font(.muli(20, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(
                    "To turn what you say into an Entry, your recording is sent to AssemblyAI to make " +
                    "a transcript, then that transcript is sent to Anthropic's Claude. Nothing else " +
                    "about you or your Lists is shared."
                )
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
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
