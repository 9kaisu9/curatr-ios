import SwiftUI

/// The one sheet behind a List's Sort & Filter button, holding both halves of its `EntryQuery`.
/// Edits are made to a draft and only reach the List on Apply; Cancel, × and swiping the sheet away
/// all leave the List exactly as it was.
///
/// **Sort** is a priority list of factors, each with its own direction: the top one orders the
/// List, each one below only orders Entries tied on everything above it, and newest first settles
/// whatever's left. Factors are added from the keys `EntrySortKey.available(in:)` offers — Date
/// added among them, for oldest first — reordered by long-pressing and dragging, flipped by tapping
/// their direction, and removed with × or all at once with Clear All.
///
/// **Filter** works the same way: filters are added one at a time from what this List can be
/// filtered on — Favorites only (#192), a range on the Rating or a Number or Date Field, an answer on
/// a Boolean Field, Options on a Single- or Multi-Select Field — and removed with ×. Every filter set
/// must hold for an Entry to show; one added but not yet set narrows nothing. An area set on the map
/// by "Search this area" (#158) shows here as "In this area", to be removed but not added; while the
/// List has Places off it's hidden, and kept.
///
/// The whole sheet is one `List` rather than a `ScrollView`, since that's what gives the sort
/// factors drag-to-reorder; it's styled to read as Curatr's usual cards on its usual background.
struct EntrySortFilterSheet: View {
    let schema: SchemaDraft
    /// The List's fetched Entries, for which retired Options an Option filter still offers.
    let entries: [Entry]
    /// Where the phone is: picking Distance asks for access to it there and then, and the sort says
    /// when it's been refused.
    let location: PhoneLocation
    /// Handed the draft's sort factors and filters on Apply. Never called on Cancel.
    let onApply: (_ sorts: [EntrySort], _ filters: [EntryFilter]) -> Void
    /// The draft being edited, starting from what the List shows now.
    @State private var query: EntryQuery
    @Environment(\.dismiss) private var dismiss

    init(
        query: EntryQuery,
        schema: SchemaDraft,
        entries: [Entry],
        location: PhoneLocation,
        onApply: @escaping (_ sorts: [EntrySort], _ filters: [EntryFilter]) -> Void
    ) {
        self.schema = schema
        self.entries = entries
        self.location = location
        self.onApply = onApply
        _query = State(initialValue: query)
    }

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
            .curatrScrollEdgeLine()
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            actionBar
        }
        .background(CuratrColor.background)
        // A factor or filter left over from a Field since deleted, or from Ratings switched off,
        // isn't applied and can't be edited here, so it's dropped rather than kept as an invisible row.
        .onAppear {
            query.sorts.removeAll { !availableKeys.contains($0.key) }
            query.filters.removeAll { $0.subject != .area && !availableSubjects.contains($0.subject) }
        }
    }

    private var actionBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
            HStack(spacing: CuratrSpacing.medium) {
                CuratrPillButton(title: "Cancel", filled: false, fillWidth: true) { dismiss() }
                CuratrPillButton(title: "Apply", fillWidth: true) {
                    onApply(query.sorts, query.filters)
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
            HStack(spacing: CuratrSpacing.small) {
                let unusedKeys = availableKeys.filter { key in !query.sorts.contains { $0.key == key } }
                if !unusedKeys.isEmpty {
                    CuratrMenu(items: unusedKeys.map { key in
                        CuratrMenuItem(key.label(in: schema)) {
                            query.sorts.append(EntrySort(key: key, ascending: key.ascendsByDefault(in: schema)))
                            if key == .distance {
                                location.askForAccess()
                            }
                        }
                    }) {
                        addMenuLabel(query.sorts.isEmpty ? "+ Sort By" : "+ Then By")
                    }
                }
                Spacer(minLength: 0)
                if !query.sorts.isEmpty {
                    CuratrPillButton(title: "Clear All", filled: false) { query.sorts = [] }
                }
            }
            if query.sorts.contains(where: { $0.key == .distance }), location.access == .refused {
                HStack(spacing: CuratrSpacing.medium) {
                    Text("Distance needs your location. Until it's allowed, the other sorts order this List.")
                        .curatrText(.caption)
                    Spacer(minLength: 0)
                    OpenSettingsButton()
                }
            }
            // Once Date added is a factor it settles every tie itself, so the fallback never shows.
            if !query.sorts.contains(where: { $0.key == .dateAdded }) {
                Text(query.sorts.isEmpty ? "Newest first" : "Then newest first")
                    .curatrText(.caption)
            }
        }
        .curatrListRow()
    }

    private func sortRow(_ sort: EntrySort) -> some View {
        HStack(spacing: CuratrSpacing.medium) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(CuratrColor.secondaryText)
                .accessibilityHidden(true)
            Text(sort.key.label(in: schema))
                .curatrText(.rowTitle)
                .lineLimit(1)
            Spacer(minLength: CuratrSpacing.small)
            Button { toggleDirection(of: sort.key) } label: {
                HStack(spacing: CuratrSpacing.xs) {
                    Image(systemName: sort.ascending ? "arrow.up" : "arrow.down")
                    Text(sort.key.directionLabel(ascending: sort.ascending, in: schema))
                }
                .lineLimit(1)
                .fixedSize()
                .curatrText(.control)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(CuratrColor.surface)
                .curatrPillShape()
            }
            .buttonStyle(.curatr)
            .accessibilityHint("Switches between ascending and descending")
            removeButton(accessibilityLabel: "Remove \(sort.key.label(in: schema)) from sort") {
                query.sorts.removeAll { $0.key == sort.key }
            }
        }
        .padding(.horizontal, CuratrSpacing.cardPadding)
        .padding(.vertical, CuratrSpacing.small)
        .background(CuratrColor.surface)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }

    /// The pill a "+ Sort By" or "+ Add Filter" menu opens from, matching an outline `CuratrPillButton`.
    private func addMenuLabel(_ title: String) -> some View {
        Text(title)
            .curatrText(.button)
            .padding(.horizontal, CuratrSpacing.large)
            .frame(minHeight: 44)
            .background(CuratrColor.surface)
            .curatrPillShape()
    }

    private func removeButton(accessibilityLabel: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CuratrColor.text)
                .frame(width: 32, height: 32)
                .background(CuratrColor.surface)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(accessibilityLabel)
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

    /// What this List can be filtered on: whether an Entry is a Favorite, which every List can be,
    /// its Rating while Ratings are on, and every Field but a Text or Photo one.
    private var availableSubjects: [EntryFilterSubject] {
        let fields = schema.fields.filter { $0.type != .text && $0.type != .photo }.map { EntryFilterSubject.field($0.id) }
        return [.favorite] + (schema.ratingEnabled ? [.rating] : []) + fields
    }

    /// Whether a filter on `subject` has a card: anything that can be added here, and an area while
    /// the List uses Places.
    private func isShown(_ subject: EntryFilterSubject) -> Bool {
        subject == .area ? schema.placesEnabled : availableSubjects.contains(subject)
    }

    @ViewBuilder
    private var filterSection: some View {
        ForEach(filters.filter { isShown($0.subject) }, id: \.subject) { filter in
            filterCard(filter.subject)
                .curatrListRow()
        }

        let unusedSubjects = availableSubjects.filter { subject in !filters.contains { $0.subject == subject } }
        HStack(spacing: CuratrSpacing.small) {
            if !unusedSubjects.isEmpty {
                CuratrMenu(items: unusedSubjects.map { subject in
                    CuratrMenuItem(label(for: subject)) { addFilter(on: subject) }
                }) {
                    addMenuLabel("+ Add Filter")
                }
            }
            Spacer(minLength: 0)
            if filters.contains(where: { isShown($0.subject) }) {
                // An area hidden while Places are off is kept, as it is everywhere else.
                CuratrPillButton(title: "Clear All", filled: false) { filters.removeAll { isShown($0.subject) } }
            }
        }
        .curatrListRow()
    }

    private func filterCard(_ subject: EntryFilterSubject) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                HStack {
                    Text(label(for: subject))
                        .curatrText(.rowTitle)
                    Spacer(minLength: CuratrSpacing.small)
                    removeButton(accessibilityLabel: "Remove \(label(for: subject)) filter") {
                        setFilter(nil, for: subject)
                    }
                }
                control(for: subject)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func label(for subject: EntryFilterSubject) -> String {
        switch subject {
        case .rating: "Rating"
        case .area: "In this area"
        case .favorite: "Favorites"
        case let .field(fieldID): schema.field(fieldID)?.displayName ?? "Field"
        }
    }

    /// A newly added filter starts unset, so it narrows nothing until it's given a range or an
    /// Option — except a Boolean one, which has no unset answer and so starts on Yes, and Favorites
    /// only, which has nothing to set.
    private func addFilter(on subject: EntryFilterSubject) {
        let filter: EntryFilter? = switch subject {
        case .rating:
            .ratingRange(min: nil, max: nil)
        case .area:
            // Only ever set from the map.
            nil
        case .favorite:
            .favoritesOnly
        case let .field(fieldID):
            switch schema.field(fieldID)?.type {
            case .number: .numberRange(fieldID, min: nil, max: nil)
            case .date: .dateRange(fieldID, from: nil, through: nil)
            case .boolean: .boolean(fieldID, true)
            case .singleSelect, .multiSelect: .options(fieldID, [])
            case .text, .photo, nil: nil
            }
        }
        setFilter(filter, for: subject)
    }

    @ViewBuilder
    private func control(for subject: EntryFilterSubject) -> some View {
        switch subject {
        case .rating:
            rangeFields(.rating, lowerBound: 0, upperBound: 10, fractionLength: 1)
        case .area:
            Text("Entries whose Place is inside the area searched on the map.")
                .curatrText(.caption)
        case .favorite:
            Text("Only the Entries marked as Favorites.")
                .curatrText(.caption)
        case let .field(fieldID):
            if let field = schema.field(fieldID) {
                control(for: field)
            }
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
                .curatrText(.secondary)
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
                switch subject {
                case .rating: setFilter(.ratingRange(min: min, max: max), for: subject)
                case let .field(fieldID): setFilter(.numberRange(fieldID, min: min, max: max), for: subject)
                case .area, .favorite: break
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
                CuratrDatePill(title: title, date: Binding(get: { value }, set: { date.wrappedValue = $0 }))
            }
        }
    }

    /// One end of a Date range, widened to the whole day picked: a range runs from the start of its
    /// first day to the end of its last, so an Entry dated either day is inside it. The picker shows
    /// local days and the range holds stored ones; `CalendarDay` crosses between them.
    private func dateBinding(_ fieldID: FieldDraft.ID, isFrom: Bool) -> Binding<Date?> {
        Binding(
            get: {
                guard case let .dateRange(_, from, through) = filter(for: .field(fieldID)) else { return nil }
                return (isFrom ? from : through).map { CalendarDay.pickerDate(for: $0) }
            },
            set: { newValue in
                var (from, through): (Date?, Date?) = (nil, nil)
                if case let .dateRange(_, currentFrom, currentThrough) = filter(for: .field(fieldID)) {
                    (from, through) = (currentFrom, currentThrough)
                }
                let day = newValue.map { CalendarDay.value(forPicked: $0) }
                if isFrom {
                    from = day
                } else {
                    through = day.map(CalendarDay.endOfDay)
                }
                setFilter(.dateRange(fieldID, from: from, through: through), for: .field(fieldID))
            }
        )
    }

    // MARK: Equality

    private func booleanPills(_ fieldID: FieldDraft.ID) -> some View {
        let answer: Bool? = if case let .boolean(_, answer) = filter(for: .field(fieldID)) { answer } else { nil }
        return HStack(spacing: CuratrSpacing.small) {
            pill("Yes", isSelected: answer == true) { setFilter(.boolean(fieldID, true), for: .field(fieldID)) }
            pill("No", isSelected: answer == false) { setFilter(.boolean(fieldID, false), for: .field(fieldID)) }
        }
    }

    /// The Field's live Options, plus any retired one an Entry in this List still holds.
    private func optionPills(_ field: FieldDraft) -> some View {
        let picked: Set<FieldOptionDraft.ID> = if case let .options(_, picked) = filter(for: .field(field.id)) { picked } else { [] }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(EntryFilter.offeredOptions(for: field, in: entries)) { option in
                    pill(option.name, isSelected: picked.contains(option.id)) {
                        var updated = picked
                        if updated.remove(option.id) == nil { updated.insert(option.id) }
                        setFilter(.options(field.id, updated), for: .field(field.id))
                    }
                }
            }
        }
    }

    private func pill(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .curatrText(.control)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isSelected ? CuratrColor.selected : CuratrColor.surface)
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
        case .dateAdded: "Date added"
        case .name: "Name"
        case .rating: "Rating"
        case .distance: "Distance"
        case .field: field(in: schema)?.displayName ?? "Field"
        }
    }

    /// Which way a sort first runs once this key is picked: the way someone sorting by it most
    /// likely wants — A to Z, newest, best rated or nearest first, largest or latest first.
    func ascendsByDefault(in schema: SchemaDraft) -> Bool {
        switch self {
        case .name, .distance: true
        case .dateAdded, .rating: false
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
        case (.dateAdded, _): return ascending ? "Oldest first" : "Newest first"
        case (.distance, _): return ascending ? "Nearest first" : "Farthest first"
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
