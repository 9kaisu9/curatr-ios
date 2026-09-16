import Foundation

/// The value an Entry holds for one Field, one case per `FieldType`. `.photo` always carries
/// `nil` — Photo capture isn't wired up yet (see `EntryDraft`'s doc comment) — kept as a case with
/// associated `Data?` rather than omitted so the mapping to `FieldType` stays one-to-one and needs
/// no reshaping once real capture exists.
enum FieldValue: Equatable, Sendable {
    case text(String)
    case number(Double)
    case date(Date)
    case boolean(Bool)
    case singleSelect(FieldOptionDraft.ID)
    case multiSelect([FieldOptionDraft.ID])
    case photo(Data?)
}
