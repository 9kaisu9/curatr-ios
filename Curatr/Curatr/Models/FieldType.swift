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
}
