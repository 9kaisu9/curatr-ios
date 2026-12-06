import SwiftUI

/// What an Entry holds below its header while viewing (#282): one bordered sheet with a row per
/// Field, in the Schema's order, and its Place's map as the last row. With no Fields it's the map
/// alone, and with no Place either there's no sheet.
///
/// Each row is the Field's name on the List's tint, a rule, and its value on white, shaped by type:
/// Options as chips and Yes as a pill in the List's accent, Photos as tiles, the rest as text. At
/// accessibility text sizes the name runs full width above its value instead. A row reads as one
/// element, "name, value", except a Photo Field's, whose tiles each open their Photo.
///
/// The sheet is a container, not a control: flat, and never pressed (ADR-0017). Its text never takes
/// the page's ink: black on white, and on the tint and accent whichever reads (ADR-0018).
struct EntrySpecSheet: View {
    let entry: Entry
    let schema: SchemaDraft
    /// Shows the Entry on its List's map, when the screen behind can.
    var showOnListMap: (() -> Void)?
    let onOpenPhoto: (PhotoID) -> Void

    /// Read here, outside the sheet's own shape, which goes back to Curatr's page inside it.
    @Environment(\.curatrPage) private var page
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The share of the sheet's width the names take beside their values.
    private static let nameShare: CGFloat = 1 / 3

    var body: some View {
        let place = entry.place(in: schema)
        if !schema.fields.isEmpty || place != nil {
            VStack(spacing: 0) {
                ForEach(schema.fields) { field in
                    if field.id != schema.fields.first?.id {
                        CuratrEdgeLine()
                    }
                    row(field)
                }
                if let place {
                    if !schema.fields.isEmpty {
                        CuratrEdgeLine()
                    }
                    PlaceMap(place: place, showOnListMap: showOnListMap)
                }
            }
            .curatrShape(.card, fill: CuratrColor.surface)
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ field: FieldDraft) -> some View {
        let value = entry.fieldValues[field.id]
        let spoken = "\(field.displayName), \(spokenValue(value, in: field))"
        let isPhotos = value?.photoIDs != nil
        VStack(spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                name(field, spoken: isPhotos ? spoken : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(page.tint)
                CuratrEdgeLine()
                self.value(value, in: field)
                    .padding(CuratrSpacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(!isPhotos)
            } else {
                SpecSheetRowLayout(nameShare: Self.nameShare) {
                    page.tint
                    name(field, spoken: isPhotos ? spoken : nil)
                    CuratrEdgeLine(isVertical: true)
                    self.value(value, in: field)
                        .padding(CuratrSpacing.medium)
                        .accessibilityHidden(!isPhotos)
                }
            }
        }
        // Photo tiles are buttons of their own, so that row reads as its name, then each tile.
        .modifier(SpecSheetRowAccessibility(label: isPhotos ? nil : spoken))
    }

    /// The Field's name, read as `spoken` where it's read apart from its value, and otherwise only
    /// as part of its row.
    private func name(_ field: FieldDraft, spoken: String?) -> some View {
        Text(field.displayName)
            .curatrText(.control, color: page.onTint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(CuratrSpacing.medium)
            .accessibilityLabel(Text(spoken ?? field.displayName))
            .accessibilityHidden(spoken == nil)
    }

    @ViewBuilder
    private func value(_ value: FieldValue?, in field: FieldDraft) -> some View {
        switch value {
        case let .photo(photoIDs):
            PhotoFieldValueRow(photoIDs: photoIDs, onOpen: onOpenPhoto)
        case let .boolean(isYes):
            chip(value?.displayText(in: field) ?? "", isFilled: isYes)
        case let value? where !value.chosenOptions(in: field).isEmpty:
            ChipFlowLayout {
                ForEach(value.chosenOptions(in: field)) { option in
                    chip(option.name, isFilled: true)
                }
            }
        case let value?:
            if let text = value.displayText(in: field) {
                Text(text)
                    .curatrText(.body)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                noValue
            }
        case nil:
            noValue
        }
    }

    private var noValue: some View {
        Text("—")
            .curatrText(.body, color: CuratrColor.secondaryText)
    }

    /// A value as a flat chip: the List's accent when `isFilled`, white otherwise.
    private func chip(_ title: String, isFilled: Bool) -> some View {
        Text(title)
            .curatrText(.control, color: isFilled ? page.onAccent : CuratrColor.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, CuratrSpacing.small)
            .padding(.vertical, CuratrSpacing.xs)
            .curatrShape(.pill, fill: isFilled ? page.accent : CuratrColor.surface)
    }

    /// The value as VoiceOver reads it after the name.
    private func spokenValue(_ value: FieldValue?, in field: FieldDraft) -> String {
        if let photoIDs = value?.photoIDs {
            return photoIDs.count == 1 ? "1 photo" : "\(photoIDs.count) photos"
        }
        return value?.displayText(in: field) ?? "No value"
    }
}

/// Reads a row as one element with `label`, or leaves its parts apart when there's none. The parts
/// hide themselves too: inside a custom `Layout`, ignoring them here isn't enough.
private struct SpecSheetRowAccessibility: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isStaticText)
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

/// A name on its tint, a rule and a value side by side: the name a fixed share of the width,
/// wrapping within it, and all as tall as the taller of the name and the value. The name sits on the
/// same baseline as the value's first line, where the value has text.
///
/// Its subviews are the tint, the name, the rule and the value, in that order.
private struct SpecSheetRowLayout: Layout {
    let nameShare: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: measure(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let row = measure(width: bounds.width, subviews: subviews)
        let (tint, name, rule, value) = (subviews[0], subviews[1], subviews[2], subviews[3])
        let origin = bounds.origin
        tint.place(at: origin, proposal: ProposedViewSize(width: row.nameWidth, height: bounds.height))
        name.place(at: CGPoint(x: origin.x, y: origin.y + row.nameDrop), proposal: ProposedViewSize(width: row.nameWidth, height: nil))
        rule.place(at: CGPoint(x: origin.x + row.nameWidth, y: origin.y), proposal: ProposedViewSize(width: row.ruleWidth, height: bounds.height))
        value.place(
            at: CGPoint(x: origin.x + row.nameWidth + row.ruleWidth, y: origin.y + row.valueDrop),
            proposal: ProposedViewSize(width: row.valueWidth, height: nil)
        )
    }

    /// Where a row's parts go, worked out once for sizing and again for placing.
    private struct Row {
        var nameWidth: CGFloat
        var ruleWidth: CGFloat
        var valueWidth: CGFloat
        /// How far each is moved down to share a baseline.
        var nameDrop: CGFloat
        var valueDrop: CGFloat
        var height: CGFloat
    }

    private func measure(width: CGFloat, subviews: Subviews) -> Row {
        let ruleWidth = subviews[2].sizeThatFits(ProposedViewSize(width: nil, height: 0)).width
        let nameWidth = (width * nameShare).rounded()
        let valueWidth = max(0, width - nameWidth - ruleWidth)
        let name = subviews[1].dimensions(in: ProposedViewSize(width: nameWidth, height: nil))
        let value = subviews[3].dimensions(in: ProposedViewSize(width: valueWidth, height: nil))
        // A value with no text, such as Photos, reports its bottom as its baseline: the name stays at the top.
        let valueBaseline = value[.firstTextBaseline]
        let offset = valueBaseline < value.height ? valueBaseline - name[.firstTextBaseline] : 0
        let (nameDrop, valueDrop) = (max(0, offset), max(0, -offset))
        return Row(
            nameWidth: nameWidth,
            ruleWidth: ruleWidth,
            valueWidth: valueWidth,
            nameDrop: nameDrop,
            valueDrop: valueDrop,
            height: max(name.height + nameDrop, value.height + valueDrop)
        )
    }
}
