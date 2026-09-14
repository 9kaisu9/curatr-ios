import Foundation

/// One Field as held by a `SchemaDraft` while it is being built or edited.
struct FieldDraft: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var type: FieldType
    var isRequired: Bool
    var options: [FieldOptionDraft]
    var lowerBound: Double?
    var upperBound: Double?
    /// This Field's position in the Schema's ordered Field list, kept in sync by
    /// `SchemaDraft.moveField(from:to:)` and every other mutation that changes the list's shape.
    var position: Int
    /// Load-time-only metadata, present only when editing an existing Schema: whether any Entry
    /// has ever written a value into this Field. Always `false` on a brand-new, unsaved List.
    var hasValues: Bool
    /// Load-time-only metadata: how many of the List's Entries currently have no value here.
    /// Only meaningful once `isRequired` is being newly set to `true`. Always `0` on a
    /// brand-new, unsaved List.
    var missingCount: Int

    init(
        id: UUID = UUID(),
        name: String = "",
        type: FieldType,
        isRequired: Bool = false,
        options: [FieldOptionDraft] = [],
        lowerBound: Double? = nil,
        upperBound: Double? = nil,
        position: Int,
        hasValues: Bool = false,
        missingCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.isRequired = isRequired
        self.options = options
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.position = position
        self.hasValues = hasValues
        self.missingCount = missingCount
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The name shown wherever this Field is displayed: its own name once given one,
    /// or "Field #N" (1-based on `position`) while it's still unnamed.
    var displayName: String {
        trimmedName.isEmpty ? "Field #\(position + 1)" : trimmedName
    }

    /// A short caption describing how this Field will appear when adding an Entry — used by
    /// `EntryPreviewView`. Mirrors `FieldType.pillLabel`'s pattern of the model owning its own
    /// type-to-label mapping rather than a view switching over `FieldType`; unlike `pillLabel`,
    /// this one needs the Field's own data (bounds, live Option names), not just its type.
    var previewCaption: String {
        switch type {
        case .text:
            return "Text field"
        case .number:
            let bounds = numberBoundsCaption
            return bounds.isEmpty ? "Number" : "Number (\(bounds))"
        case .date:
            return "Date picker"
        case .boolean:
            return "Yes / No"
        case .singleSelect, .multiSelect:
            let liveOptionNames = options.filter { !$0.retired }.map(\.name).joined(separator: ", ")
            return liveOptionNames.isEmpty ? "No options yet" : liveOptionNames
        case .photo:
            return "Up to 10 photos"
        }
    }

    private var numberBoundsCaption: String {
        switch (lowerBound, upperBound) {
        case let (.some(lower), .some(upper)): "\(lower.formatted())–\(upper.formatted())"
        case let (.some(lower), nil): "≥\(lower.formatted())"
        case let (nil, .some(upper)): "≤\(upper.formatted())"
        default: ""
        }
    }
}
