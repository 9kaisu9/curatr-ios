import SwiftUI

/// The screen a tap on Add Entry's mic shows until the Account has allowed Voice Entry, per Apple
/// Guideline 5.1.2(i) (#18 item 6): names both the transcription and extraction providers
/// explicitly and gates the very first recording this Account would ever send. Accepting or
/// declining is handed back to `AddEntryView`, which persists the decision via
/// `VoiceEntryConsentStore`; once allowed it doesn't show again unless the Account turns Voice Entry
/// off from its Profile, while "Not Now" lets the next tap on the mic ask again. Neither answer is
/// the bigger button.
///
/// One consent covers Voice Entry and Describe a List (#245), so it's worded for both and shown,
/// titled for whichever asked, by Add Entry's mic and by Create List's Describe a List.
struct VoiceEntryConsentView: View {
    var title = "Voice Entry"
    var onDecision: (Bool) -> Void

    var body: some View {
        VStack(spacing: CuratrSpacing.section) {
            Spacer()
            VStack(spacing: CuratrSpacing.small) {
                Text(title)
                    .curatrText(.modalTitle)
                Text(
                    Self.wording
                )
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            VStack(spacing: CuratrSpacing.medium) {
                // Equal weight: saying no must be as easy and as prominent as saying yes (Children's
                // code standard 13; #194).
                CuratrPillButton(title: "Allow \(title)", filled: false, fillWidth: true, action: { onDecision(true) })
                CuratrPillButton(title: "Not Now", filled: false, fillWidth: true, action: { onDecision(false) })
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
    }
}

extension VoiceEntryConsentView {
    /// What the consent says, for Voice Entry and Describe a List alike (#245).
    static let wording =
        "What you say or type is sent to AI to fill in an Entry or a List. A recording goes to " +
        "AssemblyAI to make a transcript, then the transcript, or what you typed, goes to " +
        "Anthropic's Claude. A List's description is never kept. Nothing else about you or your " +
        "Lists is shared. You can turn this off any time from your Profile."
}
