import SwiftUI

/// The two-column grid of List cards that home and the List browser both show.
struct ListGrid: View {
    let lists: [ListSummary]
    let onEdit: (ListSummary) -> Void

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: CuratrSpacing.medium), GridItem(.flexible())],
            spacing: CuratrSpacing.medium
        ) {
            ForEach(lists) { list in
                ListCard(list: list, onEdit: { onEdit(list) })
            }
        }
    }
}

/// One List in a two-column grid (home and the List browser alike), coloured by its own icon: a symbol icon's background
/// becomes the card's, and its symbol colour the text's, so each List reads at a glance as itself.
/// A photo icon, or none, keeps the plain white card with black text. Tapping the card opens its
/// Entries; long-pressing it offers Edit List.
struct ListCard: View {
    let list: ListSummary
    let onEdit: () -> Void

    var body: some View {
        NavigationLink(value: list) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                iconArea
                Spacer(minLength: CuratrSpacing.medium)
                Text(list.details.name)
                    .font(.muli(17, bold: true))
                    .foregroundStyle(foreground)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !list.details.description.isEmpty {
                    Text(list.details.description)
                        .font(.muli(13))
                        .foregroundStyle(foreground.opacity(0.75))
                        .lineLimit(1)
                }
            }
            .padding(CuratrSpacing.cardPadding)
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
            .background(background)
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            .contentShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .contextMenu {
            Button("Edit List", systemImage: "pencil", action: onEdit)
        }
    }

    /// Nothing at all when there's no icon — the name and description take the card alone.
    @ViewBuilder
    private var iconArea: some View {
        switch list.details.icon {
        case let .symbol(name, _, _):
            Image(systemName: name)
                .font(.system(size: 30))
                .foregroundStyle(foreground)
                .frame(height: 40)
        case .photo:
            ListIconView(icon: list.details.icon)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        case .none:
            EmptyView()
        }
    }

    private var foreground: Color {
        if case let .symbol(_, iconColor, _) = list.details.icon { iconColor.color } else { CuratrColor.black }
    }

    private var background: Color {
        if case let .symbol(_, _, backgroundColor) = list.details.icon { backgroundColor.color } else { CuratrColor.white }
    }
}
