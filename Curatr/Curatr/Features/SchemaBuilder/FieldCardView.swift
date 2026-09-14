import SwiftUI

/// One Field in the builder's Field list: a name entry, a Field-Type pill row, that type's
/// inline config (Number bounds, or a Select's Options editor), a Required checkbox, and a
/// delete control — all inside a single expanding card. Collapsed, it shows just the display
/// name.
struct FieldCardView: View {
    @Binding var field: FieldDraft
    var isExpanded: Bool
    var onToggleExpanded: () -> Void
    var onDeleteRequested: () -> Void

    @State private var newOptionName = ""

    var body: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                header
                if isExpanded {
                    expandedContent
                }
            }
        }
    }

    private var header: some View {
        Button(action: onToggleExpanded) {
            HStack {
                Text(field.displayName)
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .foregroundStyle(CuratrColor.gray)
            }
        }
        .buttonStyle(.curatr)
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            CuratrTextField(placeholder: "Field name", text: $field.name)
            typeRow
            if field.type.needsBounds {
                boundsConfig
            }
            if field.type.needsOptions {
                optionsEditor
            }
            CuratrCheckbox(title: "Required field", isOn: $field.isRequired)
            Button(action: onDeleteRequested) {
                Text("Delete")
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.error)
            }
            .buttonStyle(.curatr)
        }
    }

    // MARK: Field Type

    private var typeRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(FieldType.pillOrder) { type in
                    typePill(for: type)
                }
            }
        }
    }

    private func typePill(for type: FieldType) -> some View {
        let isActive = field.type == type
        return Button {
            field.type = type
        } label: {
            Text(type.pillLabel)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isActive ? CuratrColor.primaryActive : CuratrColor.white)
                .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(.curatr)
    }

    // MARK: Number bounds

    private var boundsConfig: some View {
        HStack(spacing: CuratrSpacing.medium) {
            boundField(label: "Min", value: $field.lowerBound)
            boundField(label: "Max", value: $field.upperBound)
        }
    }

    private func boundField(label: String, value: Binding<Double?>) -> some View {
        HStack(spacing: CuratrSpacing.xs) {
            Text(label)
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
            TextField("none", value: value, format: .number)
                .keyboardType(.decimalPad)
                .font(.muli(14))
                .padding(.horizontal, CuratrSpacing.small)
                .frame(width: 64, height: 36)
                .background(CuratrColor.white)
                .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Capsule())
        }
    }

    // MARK: Options

    private var optionsEditor: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            if !field.options.isEmpty {
                ChipFlowLayout(spacing: CuratrSpacing.small) {
                    ForEach(field.options) { option in
                        optionChip(for: option)
                    }
                }
            }
            CuratrTextField(placeholder: "Type option and press return", text: $newOptionName)
                .onSubmit(addOption)
        }
    }

    private func optionChip(for option: FieldOptionDraft) -> some View {
        Button {
            field.options.removeAll { $0.id == option.id }
        } label: {
            HStack(spacing: CuratrSpacing.xs) {
                Text(option.name)
                    .font(.muli(13, bold: true))
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
            }
            .foregroundStyle(CuratrColor.black)
            .padding(.horizontal, CuratrSpacing.medium)
            .padding(.vertical, CuratrSpacing.xs)
            .background(CuratrColor.primary)
            .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
        }
        .buttonStyle(.curatr)
    }

    private func addOption() {
        let trimmed = newOptionName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        field.options.append(FieldOptionDraft(name: trimmed))
        newOptionName = ""
    }
}

/// Minimal wrapping row layout so option chips flow onto multiple lines instead of clipping
/// or forcing horizontal scroll.
private struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
