import SwiftUI

/// Page 3 of the create-List flow: Private or Public. Defaults to Private; per CONTEXT.md's
/// Sharing entry, Public couples a permanent Share Link with a listing on the owner's Profile —
/// the two always come together, never one without the other. Changeable later either way.
struct VisibilityPageView: View {
    @Binding var visibility: Visibility

    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.large) {
                Text("Who can see this List?")
                    .font(.muli(20, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .multilineTextAlignment(.center)
                Text(
                    "Private is visible only to you. Public gets a permanent Share Link and " +
                    "appears on your Profile. You can change this later."
                )
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .multilineTextAlignment(.center)
                optionRow
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
    }

    private var optionRow: some View {
        HStack(spacing: CuratrSpacing.medium) {
            optionPill(title: "Private", value: .private)
            optionPill(title: "Public", value: .public)
        }
    }

    private func optionPill(title: String, value: Visibility) -> some View {
        Button {
            visibility = value
        } label: {
            Text(title)
                .font(.muli(14, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.large)
                .frame(height: 44)
                .background(visibility == value ? CuratrColor.primaryActive : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }
}
