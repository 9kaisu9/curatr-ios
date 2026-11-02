import SwiftUI

/// The small caption label above every control on the Add Entry form — Name, Main Photo, Rating,
/// and each Field. A required one (Name always; Rating and a Field only when the Schema marks
/// them so) carries a red star instead of separate "is required" copy, so Save's own disabled
/// state is the only thing that actually blocks — the star is informational, not itself a check.
/// A value Voice Entry filled that hasn't been edited since carries a small mic after the label,
/// so it's clear what's worth checking.
struct FieldLabel: View {
    let text: String
    var isRequired: Bool = false
    var isVoiceFilled: Bool = false

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Text(text)
                .curatrText(.label)
            if isRequired {
                Text("*")
                    .curatrText(.label, color: CuratrColor.error)
            }
            if isVoiceFilled {
                Image(systemName: "mic.fill")
                    .font(.caption2)
                    .foregroundStyle(CuratrColor.secondaryText)
                    .accessibilityLabel("Filled by Voice Entry")
            }
        }
    }
}
