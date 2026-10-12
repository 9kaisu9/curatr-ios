import SwiftUI

/// The last page of a multi-page List flow (create or edit): Private or Public, plus a summary
/// recap of what's about to be saved. Defaults to Private; per CONTEXT.md's Sharing entry, Public
/// couples a permanent Share Link with a listing on the owner's Profile — the two always come
/// together, never one without the other. Changeable later either way. `actionTitle` and
/// `onSubmit` are caller-supplied so the same page serves "Create List" and "Save" alike.
///
/// `onRegenerateShareLink`, when set, adds the owner's one way to revoke a Share Link. Only the
/// edit flow sets it, and only for a List already Public in storage — a List not yet saved Public
/// has no token to regenerate. `onDeleteList`, likewise the edit flow's alone, adds deleting the
/// List.
struct VisibilityPageView: View {
    @Binding var visibility: Visibility
    let name: String
    let fieldCount: Int
    let ratingSummary: String
    let onBack: () -> Void
    let actionTitle: String
    let onSubmit: () -> Void
    let canSubmit: Bool
    var onRegenerateShareLink: (() -> Void)?
    var onDeleteList: (() -> Void)?

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Privacy Settings")
                        .font(.muli(20, bold: true))
                        .foregroundStyle(CuratrColor.black)
                    Text("Choose who can see this List.")
                        .font(.muli(14))
                        .foregroundStyle(CuratrColor.gray)
                    VStack(spacing: CuratrSpacing.medium) {
                        optionCard(
                            icon: "lock.fill",
                            title: "Private",
                            description: "Only you can see this List.",
                            value: .private
                        )
                        optionCard(
                            icon: "globe",
                            title: "Public",
                            description: "Gets a permanent Share Link and appears on your Profile.",
                            value: .public
                        )
                    }
                    .frame(maxWidth: .infinity)
                    if visibility == .public, let onRegenerateShareLink {
                        shareLinkCard(onRegenerate: onRegenerateShareLink)
                    }
                    summaryCard
                    if let onDeleteList {
                        deleteListCard(onDelete: onDeleteList)
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            .background(CuratrColor.background)
            CreateListPageActions(
                onBack: onBack,
                primaryTitle: actionTitle,
                primaryAction: onSubmit,
                primaryDisabled: !canSubmit
            )
        }
    }

    private func optionCard(icon: String, title: String, description: String, value: Visibility) -> some View {
        let isSelected = visibility == value
        return Button {
            visibility = value
        } label: {
            VStack(spacing: CuratrSpacing.small) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                    .foregroundStyle(isSelected ? CuratrColor.black : CuratrColor.gray)
                Text(title)
                    .font(.muli(16, bold: true))
                    .foregroundStyle(isSelected ? CuratrColor.black : CuratrColor.gray)
                Text(description)
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(CuratrSpacing.cardPadding)
            .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(isSelected ? CuratrColor.black : CuratrColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
    }

    private func shareLinkCard(onRegenerate: @escaping () -> Void) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Share Link")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text("Regenerating replaces this List's Share Link. Everyone holding the old link loses access at once.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                Button("Regenerate Share Link", action: onRegenerate)
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .buttonStyle(.curatr)
            }
        }
    }

    private func deleteListCard(onDelete: @escaping () -> Void) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Delete List")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text("Deletes this List with its Entries and Photos, for you and everyone it's shared with.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                Button("Delete List", action: onDelete)
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.error)
                    .buttonStyle(.curatr)
            }
        }
    }

    private var summaryCard: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("List Summary")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                summaryRow(label: "Name", value: name.isEmpty ? "Untitled" : name)
                summaryRow(label: "Rating", value: ratingSummary)
                summaryRow(label: "Fields", value: "\(fieldCount)")
                summaryRow(label: "Visibility", value: visibility == .private ? "Private" : "Public")
            }
        }
    }

    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
            Spacer()
            Text(value)
                .font(.muli(14, bold: true))
                .foregroundStyle(CuratrColor.black)
        }
    }
}
