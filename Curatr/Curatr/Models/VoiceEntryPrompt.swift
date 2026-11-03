import Foundation

/// What the Voice Entry recording screen lists so the user knows what to talk about, read off the
/// List's `SchemaDraft`: the Name, the Rating and the Place when the List uses them, then each
/// Field in Schema order with its Type and what can be said for it. Photo Fields can't be filled by
/// voice, so they're kept out of `toCover` and named in `addAfter` instead. Static while recording —
/// nothing ticks off as it's heard; once extraction is back, `value(of:in:)` reads what each row
/// ended up holding, and a Place it didn't get — none said, or none Apple could find — joins "Add
/// after" (`toCover(after:)`), to pick by hand like a Photo (#139).
struct VoiceEntryPrompt: Equatable {
    struct Item: Identifiable, Equatable {
        enum Key: Hashable {
            case name
            case rating
            case place
            case field(FieldDraft.ID)
        }

        let id: Key
        let name: String
        /// The Field's Type. Name, Rating and Place aren't Fields, so they have none.
        var type: FieldType?
        let hint: String?
        /// A select Field's live, named Options. Retired ones have left the picker, so the extractor
        /// won't choose them either.
        var options: [String] = []
        let isRequired: Bool
    }

    let toCover: [Item]
    let addAfter: [Item]

    init(schema: SchemaDraft) {
        var toCover = [Item(id: .name, name: "Name", hint: nil, isRequired: true)]
        if schema.ratingEnabled {
            toCover.append(Item(id: .rating, name: "Rating", hint: "0 to 10", isRequired: schema.ratingRequired))
        }
        if schema.placesEnabled {
            toCover.append(Item(id: .place, name: "Place", hint: "where it was", isRequired: schema.placesRequired))
        }
        var addAfter: [Item] = []
        for field in schema.fields {
            let item = Item(
                id: .field(field.id),
                name: field.displayName,
                type: field.type,
                hint: Self.hint(for: field),
                options: Self.options(for: field),
                isRequired: field.isRequired
            )
            if field.type == .photo {
                addAfter.append(item)
            } else {
                toCover.append(item)
            }
        }
        self.toCover = toCover
        self.addAfter = addAfter
        self.fields = schema.fields
    }

    private let fields: [FieldDraft]

    /// What the checklist ticks once `result` is back: `toCover`, less a Place it doesn't hold.
    func toCover(after result: EntryDraft) -> [Item] {
        toCover.filter { !isUnfoundPlace($0, in: result) }
    }

    /// What's left to add by hand once `result` is back: a Place it doesn't hold, then `addAfter`.
    func addAfter(after result: EntryDraft) -> [Item] {
        toCover.filter { isUnfoundPlace($0, in: result) } + addAfter
    }

    private func isUnfoundPlace(_ item: Item, in entry: EntryDraft) -> Bool {
        item.id == .place && entry.place == nil
    }

    /// Whether `proposal`, on a List in `style`, holds text that was written up rather than taken
    /// down as said — what the result's quiet line says, since it can't be told from the value.
    func wroteUpText(in proposal: EntryDraft, style: WritingStyle) -> Bool {
        guard style == .writtenUp else { return false }
        return proposal.fieldValues.contains { proposed in
            guard case let .text(text)? = proposed.value else { return false }
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// What `entry` holds for `item`, as the result checklist shows it beside a tick — `nil` when
    /// it holds nothing there, which the checklist shows as a miss.
    func value(of item: Item, in entry: EntryDraft) -> String? {
        switch item.id {
        case .name:
            return entry.trimmedName.isEmpty ? nil : entry.trimmedName
        case .rating:
            return entry.rating?.formatted(.number.precision(.fractionLength(1)))
        case .place:
            return entry.place?.title
        case let .field(id):
            guard let field = fields.first(where: { $0.id == id }) else { return nil }
            return entry.fieldValue(for: id)?.value?.displayText(in: field)
        }
    }

    /// What can be said, where a Field's Type alone doesn't tell: only a Number with bounds.
    private static func hint(for field: FieldDraft) -> String? {
        guard field.type.needsBounds else { return nil }
        return switch (field.lowerBound, field.upperBound) {
        case let (lower?, upper?): "\(lower.formatted()) to \(upper.formatted())"
        case let (lower?, nil): "at least \(lower.formatted())"
        case let (nil, upper?): "up to \(upper.formatted())"
        case (nil, nil): nil
        }
    }

    private static func options(for field: FieldDraft) -> [String] {
        guard field.type.needsOptions else { return [] }
        return field.options
            .filter { !$0.retired }
            .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
