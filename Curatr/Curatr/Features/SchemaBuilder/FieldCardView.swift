import SwiftUI

/// One Field in the builder's Field list: a name entry, a Field-Type pill row, that type's
/// inline config (Number bounds, or a Select's Options editor), and a Required checkbox — all
/// inside a single expanding card. The header carries the delete control alongside the
/// expand/collapse chevron: tapping it always confirms first, naming the Field; once `hasValues`
/// is true the confirmation's copy expands to say the Field disappears from the List and from new
/// Entries, that Entries which already hold a value keep it, and that the action can't be undone
/// in the app — Field soft-delete has no in-product restore, unlike an Option. Collapsed, it shows
/// the display name plus the current Field Type as a pill (the same pill styling as the expanded
/// type row's active selection) to the left of the trash icon, so the type stays visible without
/// opening the card. More than one card can be expanded at once — this view has no opinion on
/// that; it just renders whatever `isExpanded` it's given.
///
/// An Option's chip has no confirmation of its own on the live side: tapping an in-use Option
/// retires it immediately (struck-through, still shown, restorable), and tapping one that's never
/// been used — always true of one added during the current editing session — deletes it outright,
/// also immediately. Tapping a retired Option's chip restores it, immediately as well, unless a
/// live Option has since taken its name, in which case this confirms first, naming the merge
/// that's about to happen.
///
/// The header leads with a drag handle: dragging it carries the Field's id to another card's drop
/// destination (`SchemaFieldListView` decides where it lands). The handle is the only drag source,
/// so the card's own taps and text fields never start a drag. For VoiceOver, the handle offers
/// "Move up" / "Move down" actions instead, present only when the caller passes them.
struct FieldCardView: View {
    @Binding var field: FieldDraft
    var isExpanded: Bool
    var onToggleExpanded: () -> Void
    var onDeleteRequested: () -> Void
    /// Widens a locked Single-Select Field to Multi-Select — routed to `SchemaDraft.widenToMultiSelect(_:)`
    /// by the caller, since that's the only method allowed to move a Field's Type once it has values.
    var onWidenToMultiSelect: () -> Void = {}
    /// Retires an in-use Option — routed to `SchemaDraft.retireOption(_:)` by the caller, since
    /// retire-vs-delete-outright is a `SchemaDraft` decision this view only triggers.
    var onRetireOption: (FieldOptionDraft.ID) -> Void = { _ in }
    /// Un-retires an Option, merging it with any live twin that has since taken its name — routed
    /// to `SchemaDraft.restoreOption(_:)` by the caller.
    var onRestoreOption: (FieldOptionDraft.ID) -> Void = { _ in }
    /// Moves this Field one place up — `nil` when it's already first.
    var onMoveUp: (() -> Void)?
    /// Moves this Field one place down — `nil` when it's already last.
    var onMoveDown: (() -> Void)?

    @State private var newOptionName = ""
    @State private var isRangeEnabled: Bool
    @State private var showsTypeLockedAlert = false
    @State private var showsDeleteConfirmation = false
    /// The retired Option a tap on its chip is asking to restore, pending confirmation that its
    /// restore will merge it with the live twin that has since taken its name.
    @State private var optionPendingRestoreMergeConfirmation: FieldOptionDraft?
    /// Tracks only this session's off-to-on transitions of Required, so re-opening a Field
    /// that was already Required at load never resurfaces `missingValuesNote` from a stale count.
    @State private var showsMissingValuesNote = false
    /// Tracks only this session's narrowing edits to Min/Max, so a bound that was already tight
    /// at load never resurfaces the narrowing note before the owner has touched it.
    @State private var showsBoundsNarrowingNote = false

    init(
        field: Binding<FieldDraft>,
        isExpanded: Bool,
        onToggleExpanded: @escaping () -> Void,
        onDeleteRequested: @escaping () -> Void,
        onWidenToMultiSelect: @escaping () -> Void = {},
        onRetireOption: @escaping (FieldOptionDraft.ID) -> Void = { _ in },
        onRestoreOption: @escaping (FieldOptionDraft.ID) -> Void = { _ in },
        onMoveUp: (() -> Void)? = nil,
        onMoveDown: (() -> Void)? = nil
    ) {
        self._field = field
        self.isExpanded = isExpanded
        self.onToggleExpanded = onToggleExpanded
        self.onDeleteRequested = onDeleteRequested
        self.onWidenToMultiSelect = onWidenToMultiSelect
        self.onRetireOption = onRetireOption
        self.onRestoreOption = onRestoreOption
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
        _isRangeEnabled = State(
            initialValue: field.wrappedValue.lowerBound != nil || field.wrappedValue.upperBound != nil
        )
    }

    private var isTypeLocked: Bool { field.hasValues }

    var body: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                header
                if isExpanded {
                    expandedContent
                }
            }
        }
        .alert("This Field's Type is locked", isPresented: $showsTypeLockedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(
                "\(field.displayName) already holds values, so its Type can't change. "
                    + "To use a different Type, delete this Field and add a new one — existing values stay on the old Field."
            )
        }
        .confirmationDialog(
            "Delete \(field.displayName)?",
            isPresented: $showsDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: onDeleteRequested)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteConfirmationMessage)
        }
        .confirmationDialog(
            "Merge with the current \(optionPendingRestoreMergeConfirmation?.name ?? "")?",
            isPresented: Binding(
                get: { optionPendingRestoreMergeConfirmation != nil },
                set: { isPresented in
                    if !isPresented { optionPendingRestoreMergeConfirmation = nil }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Merge", role: .destructive) {
                if let option = optionPendingRestoreMergeConfirmation {
                    onRestoreOption(option.id)
                }
                optionPendingRestoreMergeConfirmation = nil
            }
            Button("Cancel", role: .cancel) { optionPendingRestoreMergeConfirmation = nil }
        } message: {
            Text(
                "Another Option named \(optionPendingRestoreMergeConfirmation?.name ?? "") has been added since. "
                    + "Restoring will merge the two — every Entry that holds either will show the same Option."
            )
        }
    }

    /// The delete confirmation's body copy: a plain one-liner naming the Field once it has never
    /// held a value, or — once `hasValues` is true — the fuller warning spelling out that the
    /// Field disappears from the List and from new Entries, that Entries which already have a
    /// value here keep it, and that the deletion can't be undone in the app.
    private var deleteConfirmationMessage: String {
        guard field.hasValues else {
            return "This removes \(field.displayName) from your Schema."
        }
        return "\(field.displayName) will disappear from this List and from new Entries. "
            + "Entries that already have a value here will keep it. "
            + "This can't be undone in the app."
    }

    private var header: some View {
        HStack {
            dragHandle
            title
            Spacer()
            if !isExpanded {
                typePillLabel(field.type, isActive: true)
            }
            Button(action: { showsDeleteConfirmation = true }) {
                Image(systemName: "trash")
                    .foregroundStyle(CuratrColor.black)
            }
            .buttonStyle(.curatr)
            Button(action: onToggleExpanded) {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .foregroundStyle(CuratrColor.gray)
            }
            .buttonStyle(.curatr)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpanded)
    }

    private var title: some View {
        Text(field.displayName)
            .font(.muli(16, bold: true))
            .foregroundStyle(CuratrColor.black)
    }

    /// Its hit area reaches past the glyph so it's comfortably grabbable without growing the
    /// header, and it swallows taps so a short press on it never expands or collapses the card.
    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(CuratrColor.gray)
            .contentShape(Rectangle().inset(by: -CuratrSpacing.medium))
            .onTapGesture {}
            .draggable(field.id.uuidString) {
                title
                    .padding(CuratrSpacing.cardPadding)
                    .background(CuratrColor.white, in: Capsule())
            }
            .accessibilityElement()
            .accessibilityLabel("Reorder \(field.displayName)")
            .accessibilityHint("Drag to move this Field, or use the actions to move it up or down.")
            .accessibilityActions {
                if let onMoveUp {
                    Button("Move up", action: onMoveUp)
                }
                if let onMoveDown {
                    Button("Move down", action: onMoveDown)
                }
            }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            CuratrTextField(placeholder: "Field name", text: $field.name)
            typeRow
            if isTypeLocked && field.type == .singleSelect {
                widenToMultiButton
            }
            if field.type.needsBounds {
                boundsConfig
            }
            if field.type.needsOptions {
                optionsEditor
            }
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                CuratrCheckbox(title: "Required field", isOn: requiredBinding)
                if showsMissingValuesNote, let note = field.missingValuesNote {
                    Text(note)
                        .font(.muli(13))
                        .foregroundStyle(CuratrColor.gray)
                }
            }
        }
    }

    /// Wraps `field.isRequired` to notice an off-to-on flip and, only then, decide whether
    /// `missingValuesNote` should appear — the toggle itself always applies regardless.
    private var requiredBinding: Binding<Bool> {
        Binding(
            get: { field.isRequired },
            set: { newValue in
                if newValue && !field.isRequired {
                    showsMissingValuesNote = field.missingValuesNote != nil
                } else if !newValue {
                    showsMissingValuesNote = false
                }
                field.isRequired = newValue
            }
        )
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
        let isLockedOut = isTypeLocked && type != field.type
        return Button {
            if isLockedOut {
                showsTypeLockedAlert = true
            } else {
                field.type = type
            }
        } label: {
            typePillLabel(type, isActive: field.type == type)
                .opacity(isLockedOut ? 0.4 : 1)
        }
        .buttonStyle(.curatr)
    }

    /// The one way out of a locked Type without going through the (also locked) picker: widening
    /// a Single-Select Field with values to Multi-Select, the sole permitted Type change.
    private var widenToMultiButton: some View {
        Button(action: onWidenToMultiSelect) {
            Text("→ Multi")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }

    /// The pill's visual chrome alone, shared by the tappable type row above and the
    /// collapsed header's read-only display of the current type.
    private func typePillLabel(_ type: FieldType, isActive: Bool) -> some View {
        Text(type.pillLabel)
            .font(.muli(13, bold: true))
            .foregroundStyle(CuratrColor.black)
            .padding(.horizontal, CuratrSpacing.medium)
            .padding(.vertical, CuratrSpacing.small)
            .background(isActive ? CuratrColor.primaryActive : CuratrColor.white)
            .curatrPillShape()
    }

    // MARK: Number bounds

    private var boundsConfig: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            CuratrCheckbox(title: "Set Min/Max", isOn: rangeEnabledBinding)
            if isRangeEnabled {
                HStack(spacing: CuratrSpacing.medium) {
                    boundField(label: "Min", value: lowerBoundBinding)
                    boundField(label: "Max", value: upperBoundBinding)
                }
            }
            if showsBoundsNarrowingNote {
                Text(
                    "Narrowing Min/Max won't touch values already saved — "
                        + "they'll stay visible even if now out of range."
                )
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
            }
        }
    }

    /// Wraps `field.lowerBound`, flagging the narrowing note whenever `hasValues` is true and the
    /// edit raises the floor (or introduces one where none existed) — the change itself always
    /// applies regardless, since `SchemaDraft` performs no validation against existing data here.
    private var lowerBoundBinding: Binding<Double?> {
        Binding(
            get: { field.lowerBound },
            set: { newValue in
                if field.hasValues, isNarrowing(from: field.lowerBound, to: newValue, narrowerIsHigher: true) {
                    showsBoundsNarrowingNote = true
                }
                field.lowerBound = newValue
            }
        )
    }

    /// The `upperBound` counterpart to `lowerBoundBinding`: flags narrowing when the edit lowers
    /// the ceiling (or introduces one where none existed).
    private var upperBoundBinding: Binding<Double?> {
        Binding(
            get: { field.upperBound },
            set: { newValue in
                if field.hasValues, isNarrowing(from: field.upperBound, to: newValue, narrowerIsHigher: false) {
                    showsBoundsNarrowingNote = true
                }
                field.upperBound = newValue
            }
        )
    }

    private func isNarrowing(from oldValue: Double?, to newValue: Double?, narrowerIsHigher: Bool) -> Bool {
        guard let newValue else { return false }
        guard let oldValue else { return true }
        return narrowerIsHigher ? newValue > oldValue : newValue < oldValue
    }

    /// Checking this shows the Min/Max inputs; unchecking hides them and clears both back to
    /// unset, so a Field's bounds never linger invisibly once the owner turns the range off.
    private var rangeEnabledBinding: Binding<Bool> {
        Binding(
            get: { isRangeEnabled },
            set: { isEnabled in
                isRangeEnabled = isEnabled
                if !isEnabled {
                    field.lowerBound = nil
                    field.upperBound = nil
                }
            }
        )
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
                .curatrPillShape()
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

    /// A retired Option stays visible (struck-through) with a restore control; a live Option shows
    /// its usual delete control, which retires it if it's in use by any Entry, or deletes it
    /// outright otherwise — an Option added this session is never in use, so it always takes the
    /// outright-delete path. Neither needs confirmation: retiring is reversible and non-destructive.
    private func optionChip(for option: FieldOptionDraft) -> some View {
        Button {
            if option.retired {
                requestRestore(option)
            } else if option.inUse {
                onRetireOption(option.id)
            } else {
                field.options.removeAll { $0.id == option.id }
            }
        } label: {
            HStack(spacing: CuratrSpacing.xs) {
                Text(option.name)
                    .font(.muli(13, bold: true))
                    .strikethrough(option.retired)
                Image(systemName: option.retired ? "arrow.uturn.backward.circle.fill" : "xmark.circle.fill")
                    .font(.caption)
            }
            .foregroundStyle(CuratrColor.black)
            .padding(.horizontal, CuratrSpacing.medium)
            .padding(.vertical, CuratrSpacing.xs)
            .background(CuratrColor.primary)
            .curatrPillShape()
            .opacity(option.retired ? 0.5 : 1)
        }
        .buttonStyle(.curatr)
    }

    /// Restores `option` immediately unless a live Option has since taken its name, in which case
    /// this asks for confirmation first, naming the merge that's about to happen.
    private func requestRestore(_ option: FieldOptionDraft) {
        if field.liveOptionIndex(named: option.name, excluding: option.id) != nil {
            optionPendingRestoreMergeConfirmation = option
        } else {
            onRestoreOption(option.id)
        }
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
