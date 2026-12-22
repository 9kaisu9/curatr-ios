import SwiftUI

/// A List's Voice Entry checklist (`VoiceEntryPrompt`): what to talk about, then what each row ended
/// up holding, with what speech can't fill under "Add after". The Voice Entry screen's, and the card
/// Siri shows (#234), so both say the same.
struct VoiceEntryChecklist: View {
    let prompt: VoiceEntryPrompt
    let entry: EntryDraft
    let toCover: [VoiceEntryPrompt.Item]
    let addAfter: [VoiceEntryPrompt.Item]
    /// How many rows show their tick yet, or nil before there's any result to tick.
    let tickedCount: Int?
    /// Siri's card is all the user sees before saving, so it also says a Place's address and the
    /// Favorite mark, which the Voice Entry screen leaves to the screens after it.
    var showsAddressAndFavorite = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            // First, as Siri shows only the top of a long card until it's scrolled.
            if showsAddressAndFavorite, entry.isFavorite {
                Label("Favorite", systemImage: FavoriteMark.glyph)
                    .curatrText(.rowTitle)
            }
            card(toCover) { index, item in
                row(item, isRevealed: tickedCount.map { index < $0 } ?? false)
            }
            if !addAfter.isEmpty {
                Text("Add after")
                    .curatrText(.caption)
                    .padding(.top, CuratrSpacing.small)
                card(addAfter) { _, item in
                    rowHeading(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One card with a line between its rows, so a long Schema reads as one list.
    private func card<Row: View>(
        _ items: [VoiceEntryPrompt.Item],
        @ViewBuilder row: @escaping (Int, VoiceEntryPrompt.Item) -> Row
    ) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Rectangle().fill(CuratrColor.faint).frame(height: 1)
                    }
                    row(index, item)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Before any result, a row is the Field to talk about and what can be said for it; once one is
    /// back, it carries ✓ and the value filled, or ○ when nothing was.
    private func row(_ item: VoiceEntryPrompt.Item, isRevealed: Bool) -> some View {
        let value = isRevealed ? prompt.value(of: item, in: entry) : nil
        return HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.small) {
            if tickedCount != nil {
                Image(systemName: value == nil ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(value == nil ? CuratrColor.secondaryText : CuratrColor.text)
                    .contentTransition(.symbolEffect(.replace))
            }
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                rowHeading(item)
                if let value {
                    Text(value)
                        .curatrText(.body)
                    if showsAddressAndFavorite, item.id == .place, let address = entry.place?.subtitle {
                        Text(address)
                            .curatrText(.secondary)
                    }
                } else if let hint = item.hint {
                    Text(hint)
                        .curatrText(.secondary)
                } else if !item.options.isEmpty {
                    SpeakableOptions(names: item.options)
                }
            }
        }
    }

    /// The name with its Field Type across from it, or under it at the accessibility text sizes,
    /// where the two wouldn't fit side by side.
    private func rowHeading(_ item: VoiceEntryPrompt.Item) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: CuratrSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: CuratrSpacing.small))
        return layout {
            FieldLabel(text: item.name, isRequired: item.isRequired)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let type = item.type {
                FieldTypeTag(type: type)
            }
        }
    }
}

/// A Field's Type on a checklist row: its icon and its word from the Schema builder.
private struct FieldTypeTag: View {
    let type: FieldType

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Image(systemName: type.systemImage)
                .font(.caption2)
                .accessibilityHidden(true)
            Text(type.pillLabel)
                .curatrFont(.caption)
        }
        .foregroundStyle(CuratrColor.secondaryText)
        .fixedSize()
    }
}

/// A select Field's Options, all of them, since hiding any would leave someone unsure what they can
/// say. They can't be tapped, so unlike the builder's chips they have a fill and no border.
private struct SpeakableOptions: View {
    let names: [String]

    var body: some View {
        ChipFlowLayout(spacing: CuratrSpacing.xs) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .curatrText(.secondary, color: CuratrColor.text)
                    .padding(.horizontal, CuratrSpacing.small)
                    .padding(.vertical, CuratrSpacing.xs)
                    .curatrShape(.pill, fill: CuratrColor.tintedSurface, border: nil)
            }
        }
        .padding(.top, CuratrSpacing.xs)
    }
}
