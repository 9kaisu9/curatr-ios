import SwiftUI

/// The frame both Sort & Filter sheets share — a List's (`EntrySortFilterSheet`) and Recent
/// Entries' (`RecentEntriesSortFilterSheet`), so they look and behave alike: the header, a Sort
/// section above a Filter section, and Cancel beside Apply at the foot. Apply calls `onApply` and
/// closes; Cancel, × and swiping the sheet away only close.
///
/// It's one `List` rather than a `ScrollView`, since that's what gives sort factors drag-to-reorder;
/// it's styled to read as Curatr's usual cards on its usual background.
struct SortFilterSheetFrame<Sort: View, Filter: View>: View {
    let onApply: () -> Void
    @ViewBuilder let sort: Sort
    @ViewBuilder let filter: Filter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Sort & Filter", onClose: { dismiss() })
            List {
                Section {
                    sort
                } header: {
                    sectionHeader("Sort")
                }
                Section {
                    filter
                } header: {
                    sectionHeader("Filter")
                }
            }
            .curatrScrollEdgeLine()
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            actionBar
        }
        .background(CuratrColor.background)
    }

    private var actionBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
            HStack(spacing: CuratrSpacing.medium) {
                CuratrPillButton(title: "Cancel", filled: false, fillWidth: true) { dismiss() }
                CuratrPillButton(title: "Apply", fillWidth: true) {
                    onApply()
                    dismiss()
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.medium)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .curatrText(.modalTitle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, CuratrSpacing.large)
            .background(CuratrColor.background)
    }
}

/// One sort factor's card: a drag handle, its name, a pill that flips its direction, and ×.
struct SortFactorRow: View {
    let label: String
    let ascending: Bool
    let directionLabel: String
    let onToggleDirection: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(CuratrColor.secondaryText)
                .accessibilityHidden(true)
            Text(label)
                .curatrText(.rowTitle)
                .lineLimit(1)
            Spacer(minLength: CuratrSpacing.small)
            Button(action: onToggleDirection) {
                HStack(spacing: CuratrSpacing.xs) {
                    Image(systemName: ascending ? "arrow.up" : "arrow.down")
                    Text(directionLabel)
                }
                .lineLimit(1)
                .fixedSize()
                .curatrText(.control)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(CuratrColor.atRest)
                .curatrPillShape()
            }
            .buttonStyle(.curatr)
            .accessibilityHint("Switches between ascending and descending")
            SortFilterRemoveButton(accessibilityLabel: "Remove \(label) from sort", action: onRemove)
        }
        .padding(.horizontal, CuratrSpacing.cardPadding)
        .padding(.vertical, CuratrSpacing.small)
        // Only holds its controls, so flat (`CuratrElevation`).
        .curatrShape(.card, fill: CuratrColor.surface)
    }
}

/// One filter's card: its name and ×, over whatever sets it.
struct FilterCard<Control: View>: View {
    let title: String
    let onRemove: () -> Void
    @ViewBuilder let control: Control

    var body: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                HStack {
                    Text(title)
                        .curatrText(.rowTitle)
                    Spacer(minLength: CuratrSpacing.small)
                    SortFilterRemoveButton(accessibilityLabel: "Remove \(title) filter", action: onRemove)
                }
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The pill a "+ Sort By" or "+ Add Filter" menu opens from, matching an outline `CuratrPillButton`.
struct SortFilterAddMenuLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .curatrText(.button, color: CuratrColor.onButton)
            .padding(.horizontal, CuratrSpacing.large)
            .frame(minHeight: 44)
            .curatrShape(.pill, fill: CuratrColor.button, border: CuratrColor.buttonBorder, elevation: .pressable)
    }
}

/// The × that removes a sort factor or a filter.
struct SortFilterRemoveButton: View {
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CuratrColor.onButton)
                .frame(width: 32, height: 32)
                .curatrShape(.iconButton, fill: CuratrColor.button, border: CuratrColor.buttonBorder, elevation: .pressable)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// A pill that picks one answer, or toggles one Option, in a filter.
struct SortFilterPill: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .curatrText(.control)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isSelected ? CuratrColor.selected : CuratrColor.atRest)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }
}

extension View {
    /// A `List` row that reads as a plain stack of cards: no row background or separator, and
    /// Curatr's screen gutters rather than the List's own insets.
    func sortFilterListRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(
                EdgeInsets(
                    top: CuratrSpacing.small / 2,
                    leading: CuratrSpacing.screenHorizontal,
                    bottom: CuratrSpacing.small / 2,
                    trailing: CuratrSpacing.screenHorizontal
                )
            )
    }
}
