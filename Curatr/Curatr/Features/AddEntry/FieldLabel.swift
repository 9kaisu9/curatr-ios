import SwiftUI

/// The small caption label above every control on the Add Entry form — Name, Main Photo, Rating,
/// and each Field. A required one (Name always; Rating and a Field only when the Schema marks
/// them so) carries a red star instead of separate "is required" copy, so Save's own disabled
/// state is the only thing that actually blocks — the star is informational, not itself a check.
struct FieldLabel: View {
    let text: String
    var isRequired: Bool = false

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Text(text)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            if isRequired {
                Text("*")
                    .font(.muli(13, bold: true))
                    .foregroundStyle(CuratrColor.error)
            }
        }
    }
}
