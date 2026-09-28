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

extension FieldValue {
    var text: String? {
        if case let .text(text) = self { text } else { nil }
    }

    var number: Double? {
        if case let .number(number) = self { number } else { nil }
    }

    var date: Date? {
        if case let .date(date) = self { date } else { nil }
    }

    var boolean: Bool? {
        if case let .boolean(boolean) = self { boolean } else { nil }
    }

    var singleSelectID: FieldOptionDraft.ID? {
        if case let .singleSelect(id) = self { id } else { nil }
    }

    var multiSelectIDs: [FieldOptionDraft.ID]? {
        if case let .multiSelect(ids) = self { ids } else { nil }
    }
}
