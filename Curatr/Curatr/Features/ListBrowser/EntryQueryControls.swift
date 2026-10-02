import SwiftUI

/// The toolbar menu that picks what a List's Entries are sorted by and which way: newest first, or
/// any key `EntrySortKey.available(in:)` offers for this List's Schema.
struct EntrySortMenu: View {
    @Binding var sort: EntrySort?
    let schema: SchemaDraft

    var body: some View {
        Menu {
            Picker("Sort by", selection: keyBinding) {
                Text("Newest first").tag(EntrySortKey?.none)
                ForEach(EntrySortKey.available(in: schema), id: \.self) { key in
                    Text(key.label(in: schema)).tag(EntrySortKey?.some(key))
                }
            }
            if let sort = appliedSort {
                Picker("Direction", selection: ascendingBinding) {
                    Text(sort.key.directionLabel(ascending: true, in: schema)).tag(true)
                    Text(sort.key.directionLabel(ascending: false, in: schema)).tag(false)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort")
    }

    /// A sort left over from a Field since deleted, or from Ratings switched off, isn't applied —
    /// so it reads here as newest first, which is what the List is actually showing.
    private var appliedSort: EntrySort? {
        sort.flatMap { EntrySortKey.available(in: schema).contains($0.key) ? $0 : nil }
    }

    private var keyBinding: Binding<EntrySortKey?> {
        Binding(
            get: { appliedSort?.key },
            set: { key in sort = key.map { EntrySort(key: $0, ascending: $0.ascendsByDefault(in: schema)) } }
        )
    }

    private var ascendingBinding: Binding<Bool> {
        Binding(
            get: { sort?.ascending ?? true },
            set: { ascending in sort?.ascending = ascending }
        )
    }
}

/// A full-screen sheet setting a List's filters: a range on its Rating and each Number and Date
/// Field, an answer on each Boolean Field, and Options on each Single- and Multi-Select Field. Every
/// condition set here must hold for an Entry to show. Edits apply as they're made.
struct EntryFilterSheet: View {
    @Binding var filters: [EntryFilter]
    let schema: SchemaDraft
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Filter", onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    if schema.ratingEnabled {
                        section("Rating") {
                            rangeFields(.rating, lowerBound: 0, upperBound: 10, fractionLength: 1)
                        }
                    }
                    ForEach(schema.fields.filter { $0.type != .text && $0.type != .photo }) { field in
                        section(field.displayName) {
                            control(for: field)
                        }
                    }
                    if filters.contains(where: { $0.applies(to: schema) }) {
                        CuratrPillButton(title: "Clear All", filled: false, fillWidth: true) { filters = [] }
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
        }
        .background(CuratrColor.background)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text(title)
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func control(for field: FieldDraft) -> some View {
        switch field.type {
        case .number:
            rangeFields(.field(field.id), lowerBound: nil, upperBound: nil, fractionLength: nil)
        case .date:
            dateRange(field.id)
        case .boolean:
            booleanPills(field.id)
        case .singleSelect, .multiSelect:
            optionPills(field)
        case .text, .photo:
            EmptyView()
        }
    }

    // MARK: Ranges

    private func rangeFields(
        _ subject: EntryFilterSubject,
        lowerBound: Double?,
        upperBound: Double?,
        fractionLength: Int?
    ) -> some View {
        HStack(spacing: CuratrSpacing.small) {
            BoundedDecimalField(value: rangeEnd(subject, isMin: true), lowerBound: lowerBound, upperBound: upperBound, fractionLength: fractionLength)
            Text("to")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
            BoundedDecimalField(value: rangeEnd(subject, isMin: false), lowerBound: lowerBound, upperBound: upperBound, fractionLength: fractionLength)
        }
    }

    private func rangeEnd(_ subject: EntryFilterSubject, isMin: Bool) -> Binding<Double?> {
        Binding(
            get: {
                switch filter(for: subject) {
                case let .ratingRange(min, max), let .numberRange(_, min, max): isMin ? min : max
                default: nil
                }
            },
            set: { newValue in
                var (min, max): (Double?, Double?) = (nil, nil)
                switch filter(for: subject) {
                case let .ratingRange(currentMin, currentMax), let .numberRange(_, currentMin, currentMax):
                    (min, max) = (currentMin, currentMax)
                default: break
                }
                if isMin { min = newValue } else { max = newValue }
                guard min != nil || max != nil else { return setFilter(nil, for: subject) }
                switch subject {
                case .rating: setFilter(.ratingRange(min: min, max: max), for: subject)
                case let .field(fieldID): setFilter(.numberRange(fieldID, min: min, max: max), for: subject)
                }
            }
        )
    }

    private func dateRange(_ fieldID: FieldDraft.ID) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            dateEnd(fieldID, title: "From", isFrom: true)
            dateEnd(fieldID, title: "Through", isFrom: false)
        }
    }

    private func dateEnd(_ fieldID: FieldDraft.ID, title: String, isFrom: Bool) -> some View {
        let date = dateBinding(fieldID, isFrom: isFrom)
        return HStack {
            CuratrCheckbox(
                title: title,
                isOn: Binding(
                    get: { date.wrappedValue != nil },
                    set: { date.wrappedValue = $0 ? Date() : nil }
                )
            )
            Spacer()
            if let value = date.wrappedValue {
                DatePicker(title, selection: Binding(get: { value }, set: { date.wrappedValue = $0 }), displayedComponents: .date)
                    .labelsHidden()
            }
        }
    }

    /// One end of a Date range, widened to the whole day picked: a range runs from the start of its
    /// first day to the end of its last, so an Entry dated any time on either day is inside it.
    ///
    /// The days are UTC ones, since that's how a Date Field's value is stored — a calendar day at UTC
    /// midnight (`SupabaseEntryRepository.dateOnlyFormatter`). The picker shows the same calendar day
    /// in local time, so west of UTC a "From 1 March" still starts at 1 March's stored midnight
    /// rather than at the local one hours later.
    private func dateBinding(_ fieldID: FieldDraft.ID, isFrom: Bool) -> Binding<Date?> {
        Binding(
            get: {
                guard case let .dateRange(_, from, through) = filter(for: .field(fieldID)) else { return nil }
                return (isFrom ? from : through).flatMap { Self.sameDay($0, from: Self.utc, to: .current) }
            },
            set: { newValue in
                var (from, through): (Date?, Date?) = (nil, nil)
                if case let .dateRange(_, currentFrom, currentThrough) = filter(for: .field(fieldID)) {
                    (from, through) = (currentFrom, currentThrough)
                }
                let day = newValue.flatMap { Self.sameDay($0, from: .current, to: Self.utc) }
                if isFrom {
                    from = day
                } else {
                    through = day.flatMap { Self.utc.dateInterval(of: .day, for: $0)?.end.addingTimeInterval(-0.001) }
                }
                setFilter(from == nil && through == nil ? nil : .dateRange(fieldID, from: from, through: through), for: .field(fieldID))
            }
        )
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Midnight, in `target`, of the calendar day `date` falls on in `source`.
    private static func sameDay(_ date: Date, from source: Calendar, to target: Calendar) -> Date? {
        target.date(from: source.dateComponents([.year, .month, .day], from: date))
    }

    // MARK: Equality

    private func booleanPills(_ fieldID: FieldDraft.ID) -> some View {
        let answer: Bool? = if case let .boolean(_, answer) = filter(for: .field(fieldID)) { answer } else { nil }
        return HStack(spacing: CuratrSpacing.small) {
            pill("Any", isSelected: answer == nil) { setFilter(nil, for: .field(fieldID)) }
            pill("Yes", isSelected: answer == true) { setFilter(.boolean(fieldID, true), for: .field(fieldID)) }
            pill("No", isSelected: answer == false) { setFilter(.boolean(fieldID, false), for: .field(fieldID)) }
        }
    }

    /// Every Option the Field has ever offered, retired ones included, since an Entry may still hold
    /// a retired one.
    private func optionPills(_ field: FieldDraft) -> some View {
        let picked: Set<FieldOptionDraft.ID> = if case let .options(_, picked) = filter(for: .field(field.id)) { picked } else { [] }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(field.options) { option in
                    pill(option.name, isSelected: picked.contains(option.id)) {
                        var updated = picked
                        if updated.remove(option.id) == nil { updated.insert(option.id) }
                        setFilter(updated.isEmpty ? nil : .options(field.id, updated), for: .field(field.id))
                    }
                }
            }
        }
    }

    private func pill(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }

    // MARK: Filters by subject

    private func filter(for subject: EntryFilterSubject) -> EntryFilter? {
        filters.first { $0.subject == subject }
    }

    private func setFilter(_ filter: EntryFilter?, for subject: EntryFilterSubject) {
        if let index = filters.firstIndex(where: { $0.subject == subject }) {
            if let filter {
                filters[index] = filter
            } else {
                filters.remove(at: index)
            }
        } else if let filter {
            filters.append(filter)
        }
    }
}

private extension EntrySortKey {
    func label(in schema: SchemaDraft) -> String {
        switch self {
        case .name: "Name"
        case .rating: "Rating"
        case .field: field(in: schema)?.displayName ?? "Field"
        }
    }

    /// Which way a sort first runs once this key is picked: the way someone sorting by it most
    /// likely wants — A to Z, best rated first, largest or latest first.
    func ascendsByDefault(in schema: SchemaDraft) -> Bool {
        switch self {
        case .name: true
        case .rating: false
        case .field:
            switch field(in: schema)?.type {
            case .number, .date: false
            default: true
            }
        }
    }

    func directionLabel(ascending: Bool, in schema: SchemaDraft) -> String {
        let type: FieldType? = if case .field = self { field(in: schema)?.type } else { nil }
        switch (self, type) {
        case (.rating, _), (_, .number?): return ascending ? "Lowest first" : "Highest first"
        case (_, .date?): return ascending ? "Earliest first" : "Latest first"
        case (_, .boolean?): return ascending ? "No first" : "Yes first"
        case (_, .singleSelect?): return ascending ? "Option order" : "Reverse Option order"
        default: return ascending ? "A to Z" : "Z to A"
        }
    }

    private func field(in schema: SchemaDraft) -> FieldDraft? {
        guard case let .field(fieldID) = self else { return nil }
        return schema.field(fieldID)
    }
}
