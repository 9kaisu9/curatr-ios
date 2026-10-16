import Foundation

/// What the Voice Entry recording screen lists so the user knows what to talk about, read off the
/// List's `SchemaDraft`: the Name, the Rating when the List uses one, then each Field in Schema
/// order with a hint of what it takes. Photo Fields can't be filled by voice, so they're kept out
/// of `toCover` and named in `addAfter` instead. Static — nothing ticks off as it's heard.
struct VoiceEntryPrompt: Equatable {
    struct Item: Equatable {
        let name: String
        let hint: String?
        let isRequired: Bool
    }

    let toCover: [Item]
    let addAfter: [Item]

    init(schema: SchemaDraft) {
        var toCover = [Item(name: "Name", hint: nil, isRequired: true)]
        if schema.ratingEnabled {
            toCover.append(Item(name: "Rating", hint: "0 to 10", isRequired: schema.ratingRequired))
        }
        var addAfter: [Item] = []
        for field in schema.fields {
            let item = Item(name: field.displayName, hint: Self.hint(for: field), isRequired: field.isRequired)
            if field.type == .photo {
                addAfter.append(item)
            } else {
                toCover.append(item)
            }
        }
        self.toCover = toCover
        self.addAfter = addAfter
    }

    private static func hint(for field: FieldDraft) -> String? {
        switch field.type {
        case .boolean:
            return "Yes/No"
        case .number:
            switch (field.lowerBound, field.upperBound) {
            case let (lower?, upper?): return "\(lower.formatted()) to \(upper.formatted())"
            case let (lower?, nil): return "at least \(lower.formatted())"
            case let (nil, upper?): return "up to \(upper.formatted())"
            case (nil, nil): return nil
            }
        case .singleSelect:
            return optionsHint("one of", field)
        case .multiSelect:
            return optionsHint("any of", field)
        case .text, .date, .photo:
            return nil
        }
    }

    /// The Field's live, named Options after `lead` — retired ones have left the picker, so the
    /// extractor won't choose them either. `nil` when none are left to offer.
    private static func optionsHint(_ lead: String, _ field: FieldDraft) -> String? {
        let names = field.options
            .filter { !$0.retired }
            .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !names.isEmpty else { return nil }
        return "\(lead) \(names.joined(separator: ", "))"
    }
}
