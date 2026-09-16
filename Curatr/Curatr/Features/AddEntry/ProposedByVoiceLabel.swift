import SwiftUI

/// The caption a proposed-but-unconfirmed value shows beneath its control — the one visual
/// distinction between a Voice Entry proposal and a value the user typed or hasn't touched, per
/// stories 28–31. Editing the value clears `wasProposedByVoice` (see `FieldValueDraft.setValue`),
/// which removes this label the moment the user acts on it.
struct ProposedByVoiceLabel: View {
    var text: String = "Proposed by Voice Entry"

    var body: some View {
        Text(text)
            .font(.muli(12, bold: true))
            .foregroundStyle(CuratrColor.gray)
    }
}
