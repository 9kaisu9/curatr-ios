import Foundation

/// A Field's Field Type. Order follows CONTEXT.md's Field entry: Text, Number, Date, Boolean,
/// Single-Select, Multi-Select, Photo — shaped to match ADR-0001's fixed value-table layout so
/// wiring real persistence later needs no reshaping.
enum FieldType: String, CaseIterable, Identifiable, Equatable, Codable, Sendable {
    case text
    case number
    case date
    case boolean
    case singleSelect
    case multiSelect
    case photo

    var id: String { rawValue }

    var needsOptions: Bool { self == .singleSelect || self == .multiSelect }
    var needsBounds: Bool { self == .number }

    /// The Field-Type pill row's order, sourced verbatim from the shipped RN reference
    /// (`create-list.tsx`'s `AnimatedFieldCard`) — distinct from this enum's own declaration
    /// order above, which instead follows ADR-0001's fixed value-table layout.
    static let pillOrder: [FieldType] = [.text, .number, .date, .singleSelect, .multiSelect, .boolean, .photo]

    /// This type's label in the pill row, sourced verbatim from the same RN reference.
    var pillLabel: String {
        switch self {
        case .text: "Text"
        case .number: "Number"
        case .date: "Date"
        case .boolean: "Yes/No"
        case .singleSelect: "Dropdown"
        case .multiSelect: "Multi"
        case .photo: "Photos"
        }
    }

    /// The icon beside `pillLabel` where a Field's Type is shown on its own, as on the Voice Entry
    /// checklist.
    var systemImage: String {
        switch self {
        case .text: "textformat"
        case .number: "number"
        case .date: "calendar"
        case .boolean: "checkmark.circle"
        case .singleSelect: "list.bullet"
        case .multiSelect: "checklist"
        case .photo: "photo"
        }
    }
}
