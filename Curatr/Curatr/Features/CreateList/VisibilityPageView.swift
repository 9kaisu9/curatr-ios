import SwiftUI

/// The last page of a multi-page List flow (create or edit): Private or Public, the Voice Entry
/// Writing Style, plus a summary recap of what's about to be saved. Defaults to Private; per
/// CONTEXT.md's Sharing entry, Public couples a permanent Share Link with a listing on the owner's
/// Profile — the two always come together, never one without the other. Changeable later either
/// way. `actionTitle` and `onSubmit` are caller-supplied so the same page serves "Create List" and
/// "Save" alike.
///
/// `onRegenerateShareLink`, when set, adds the owner's one way to revoke a Share Link. Only the
/// edit flow sets it, and only for a List already Public in storage — a List not yet saved Public
/// has no token to regenerate. `onDeleteList`, likewise the edit flow's alone, adds deleting the
/// List.
struct VisibilityPageView: View {
    @Binding var visibility: Visibility
    @Binding var writingStyle: WritingStyle
    let name: String
    let fieldCount: Int
    let ratingSummary: String
    let placesSummary: String
    let onBack: () -> Void
    let actionTitle: String
    let onSubmit: () -> Void
    let canSubmit: Bool
    var onRegenerateShareLink: (() -> Void)?
    var onDeleteList: (() -> Void)?

    /// Said the moment Public is chosen: who will see what (Children's code standard 4; #194).
    static let publicNotice = "Anyone with the link, and anyone who opens your Profile, can see this List: its Entries, Photos and Places."

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Privacy Settings")
                        .curatrText(.modalTitle)
                    Text("Choose who can see this List.")
                        .curatrText(.secondary)
                    VStack(spacing: CuratrSpacing.medium) {
                        optionCard(
                            icon: "lock.fill",
                            title: "Private",
                            description: "Only you can see this List.",
                            value: .private,
                            selection: $visibility
                        )
                        optionCard(
                            icon: "globe",
                            title: "Public",
                            description: "Gets a permanent Share Link and appears on your Profile.",
                            value: .public,
                            selection: $visibility
                        )
                    }
                    .frame(maxWidth: .infinity)
                    if visibility == .public {
                        Text(Self.publicNotice)
                            .curatrText(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if visibility == .public, let onRegenerateShareLink {
                        shareLinkCard(onRegenerate: onRegenerateShareLink)
                    }
                    writingStyleSection
                    summaryCard
                    if let onDeleteList {
                        deleteListCard(onDelete: onDeleteList)
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            .curatrScrollEdgeLine()
            .background(CuratrColor.background)
            CreateListPageActions(
                onBack: onBack,
                primaryTitle: actionTitle,
                primaryAction: onSubmit,
                primaryDisabled: !canSubmit
            )
        }
    }

    private var writingStyleSection: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Voice Entry writing style")
                .curatrText(.sectionTitle)
            Text("How Voice Entry words this List's Text Fields. It never changes anything else, and you check every value before it's saved.")
                .curatrText(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: CuratrSpacing.medium) {
                optionCard(
                    icon: "list.bullet",
                    title: WritingStyle.justTheFacts.title,
                    description: "Keeps to what you said, close to how you said it.",
                    value: .justTheFacts,
                    selection: $writingStyle
                )
                optionCard(
                    icon: "text.alignleft",
                    title: WritingStyle.writtenUp.title,
                    description: "Turns what you said into readable sentences, adding nothing you didn't say.",
                    value: .writtenUp,
                    selection: $writingStyle
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.top, CuratrSpacing.xs)
        }
    }

    private func optionCard<Value: Equatable>(
        icon: String,
        title: String,
        description: String,
        value: Value,
        selection: Binding<Value>
    ) -> some View {
        let isSelected = selection.wrappedValue == value
        return Button {
            selection.wrappedValue = value
        } label: {
            VStack(spacing: CuratrSpacing.small) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                    .foregroundStyle(isSelected ? CuratrColor.text : CuratrColor.secondaryText)
                Text(title)
                    .curatrText(.rowTitle, color: isSelected ? CuratrColor.text : CuratrColor.secondaryText)
                Text(description)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(CuratrSpacing.cardPadding)
            .background(isSelected ? CuratrColor.selected : CuratrColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(isSelected ? CuratrColor.text : CuratrColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func shareLinkCard(onRegenerate: @escaping () -> Void) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Share Link")
                    .curatrText(.sectionTitle)
                Text("Regenerating replaces this List's Share Link. Everyone holding the old link loses access at once.")
                    .curatrText(.secondary)
                Button("Regenerate Share Link", action: onRegenerate)
                    .curatrText(.control)
                    .buttonStyle(.curatr)
            }
        }
    }

    private func deleteListCard(onDelete: @escaping () -> Void) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Delete List")
                    .curatrText(.sectionTitle)
                Text("Deletes this List with its Entries and Photos, for you and everyone it's shared with.")
                    .curatrText(.secondary)
                Button("Delete List", action: onDelete)
                    .curatrText(.control, color: CuratrColor.error)
                    .buttonStyle(.curatr)
            }
        }
    }

    private var summaryCard: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("List Summary")
                    .curatrText(.sectionTitle)
                summaryRow(label: "Name", value: name.isEmpty ? "Untitled" : name)
                summaryRow(label: "Rating", value: ratingSummary)
                summaryRow(label: "Places", value: placesSummary)
                summaryRow(label: "Fields", value: "\(fieldCount)")
                summaryRow(label: "Visibility", value: visibility == .private ? "Private" : "Public")
                summaryRow(label: "Writing style", value: writingStyle.title)
            }
        }
    }

    /// At the accessibility text sizes a label beside its value would break mid-word, so it goes above.
    @ViewBuilder
    private func summaryRow(label: String, value: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text(label)
                    .curatrText(.rowTitle)
                Text(value)
                    .curatrText(.body)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                Text(label)
                    .curatrText(.rowTitle)
                Spacer()
                Text(value)
                    .curatrText(.body)
            }
        }
    }
}
