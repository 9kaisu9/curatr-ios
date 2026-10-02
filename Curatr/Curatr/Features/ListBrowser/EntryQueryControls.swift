import SwiftUI

/// The one sheet behind a List's Sort & Filter button, holding both halves of its `EntryQuery`.
/// Edits apply as they're made.
///
/// **Sort** is a priority list of factors, each with its own direction: the top one orders the
/// List, each one below only orders Entries tied on everything above it, and newest first settles
/// whatever's left. Factors are added from the keys `EntrySortKey.available(in:)` offers, reordered
/// by long-pressing and dragging, flipped by tapping their direction, and removed with ×.
///
/// **Filter** sets a range on the Rating and each Number and Date Field, an answer on each Boolean
/// Field, and Options on each Single- and Multi-Select Field. Every condition set must hold for an
/// Entry to show.
///
/// The whole sheet is one `List` rather than a `ScrollView`, since that's what gives the sort
/// factors drag-to-reorder; it's styled to read as Curatr's usual cards on its usual background.
struct EntrySortFilterSheet: View {
    @Binding var query: EntryQuery
    let schema: SchemaDraft
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Sort & Filter", onClose: { dismiss() })
            List {
                Section {
                    sortSection
                } header: {
                    sectionHeader("Sort")
                }
                Section {
                    filterSection
                } header: {
                    sectionHeader("Filter")
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(CuratrColor.background)
        // A factor left over from a Field since deleted, or from Ratings switched off, isn't applied
        // and can't be edited here, so it's dropped rather than kept as an invisible row.
        .onAppear { query.sorts.removeAll { !availableKeys.contains($0.key) } }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.muli(20, bold: true))
            .foregroundStyle(CuratrColor.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, CuratrSpacing.large)
            .background(CuratrColor.background)
    }

    // MARK: Sort

    private var availableKeys: [EntrySortKey] {
        EntrySortKey.available(in: schema)
    }

    @ViewBuilder
    private var sortSection: some View {
        ForEach(query.sorts, id: \.key) { sort in
            sortRow(sort)
                .curatrListRow()
        }
        .onMove { query.sorts.move(fromOffsets: $0, toOffset: $1) }

        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            let unusedKeys = availableKeys.filter { key in !query.sorts.contains { $0.key == key } }
            if !unusedKeys.isEmpty {
                Menu {
                    ForEach(unusedKeys, id: \.self) { key in
                        Button(key.label(in: schema)) {
                            query.sorts.append(EntrySort(key: key, ascending: key.ascendsByDefault(in: schema)))
                        }
                    }
                } label: {
                    Text(query.sorts.isEmpty ? "+ Sort By" : "+ Then By")
                        .font(.muli(16, bold: true))
                        .foregroundStyle(CuratrColor.black)
                        .padding(.horizontal, CuratrSpacing.large)
                        .frame(height: 44)
                        .background(CuratrColor.white)
                        .curatrPillShape()
                }
            }
            Text(query.sorts.isEmpty ? "Newest first" : "Then newest first")
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
        }
        .curatrListRow()
    }

    private func sortRow(_ sort: EntrySort) -> some View {
        HStack(spacing: CuratrSpacing.medium) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(CuratrColor.gray)
                .accessibilityHidden(true)
            Text(sort.key.label(in: schema))
                .font(.muli(16, bold: true))
                .foregroundStyle(CuratrColor.black)
                .lineLimit(1)
            Spacer(minLength: CuratrSpacing.small)
            Button { toggleDirection(of: sort.key) } label: {
                HStack(spacing: CuratrSpacing.xs) {
                    Image(systemName: sort.ascending ? "arrow.up" : "arrow.down")
                    Text(sort.key.directionLabel(ascending: sort.ascending, in: schema))
                }
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(CuratrColor.primaryActive)
                .curatrPillShape()
            }
            .buttonStyle(.curatr)
            .accessibilityHint("Switches between ascending and descending")
            Button { query.sorts.removeAll { $0.key == sort.key } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CuratrColor.black)
                    .frame(width: 32, height: 32)
                    .background(CuratrColor.lightGray)
                    .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                    .clipShape(Circle())
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("Remove \(sort.key.label(in: schema)) from sort")
        }
        .padding(.horizontal, CuratrSpacing.cardPadding)
        .padding(.vertical, CuratrSpacing.small)
        .background(CuratrColor.white)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }

    private func toggleDirection(of key: EntrySortKey) {
        guard let index = query.sorts.firstIndex(where: { $0.key == key }) else { return }
        query.sorts[index].ascending.toggle()
    }

    // MARK: Filter

    private var filters: [EntryFilter] {
        get { query.filters }
        nonmutating set { query.filters = newValue }
    }

    @ViewBuilder
    private var filterSection: some View {
        if schema.ratingEnabled {
            section("Rating") {
                rangeFields(.rating, lowerBound: 0, upperBound: 10, fractionLength: 1)
            }
            .curatrListRow()
        }
        ForEach(schema.fields.filter { $0.type != .text && $0.type != .photo }) { field in
            section(field.displayName) {
                control(for: field)
            }
            .curatrListRow()
        }
        if filters.contains(where: { $0.applies(to: schema) }) {
            CuratrPillButton(title: "Clear All Filters", filled: false, fillWidth: true) { filters = [] }
                .curatrListRow()
        }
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

private extension View {
    /// A `List` row that reads as a plain stack of cards: no row background or separator, and
    /// Curatr's screen gutters rather than the List's own insets.
    func curatrListRow() -> some View {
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
