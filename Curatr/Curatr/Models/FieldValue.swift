import Foundation

/// The value an Entry holds for one Field, one case per `FieldType`. A Photo Field's value names its
/// Photos in order; their bytes live in Storage, not here. It is never empty — a Field with no
/// Photos holds no value at all, like any other unset Field.
enum FieldValue: Hashable, Sendable {
    case text(String)
    case number(Double)
    case date(Date)
    case boolean(Bool)
    case singleSelect(FieldOptionDraft.ID)
    case multiSelect([FieldOptionDraft.ID])
    case photo([PhotoID])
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

extension FieldValue {
    /// CONTEXT.md, Photo: "up to ten per Field".
    static let maxPhotosPerField = 10

    var photoIDs: [PhotoID]? {
        if case let .photo(ids) = self { ids } else { nil }
    }

    /// A Photo Field's value once `added` are attached after `existing`: as many as fit under
    /// `maxPhotosPerField`, the rest dropped. `nil` when that leaves none.
    static func photos(_ existing: [PhotoID], adding added: [PhotoID]) -> FieldValue? {
        let photos = Array((existing + added).prefix(maxPhotosPerField))
        return photos.isEmpty ? nil : .photo(photos)
    }

    /// A Photo Field's value once `removed` is taken out of `existing`. `nil` when that was the last.
    static func photos(_ existing: [PhotoID], removing removed: PhotoID) -> FieldValue? {
        photos(existing.filter { $0 != removed }, adding: [])
    }
}

extension FieldValue {
    /// This value as text, for the read-only Entry screen and Voice Entry's result checklist.
    /// Options are looked up on the Field as loaded, retired ones included — an Entry holding a
    /// retired Option keeps showing it. `nil` for a Photo value, which has no text form.
    func displayText(in field: FieldDraft) -> String? {
        switch self {
        case let .text(text):
            return text
        case let .number(number):
            return number.formatted()
        case let .date(date):
            return CalendarDay.formatted(date)
        case let .boolean(boolean):
            return boolean ? "Yes" : "No"
        case .singleSelect, .multiSelect:
            let names = chosenOptions(in: field).map(\.name)
            return names.isEmpty ? nil : names.joined(separator: ", ")
        case .photo:
            return nil
        }
    }

    /// The Options a Single or Multi Select value holds, in the value's own order, looked up as
    /// `displayText` does. Empty for any other value.
    func chosenOptions(in field: FieldDraft) -> [FieldOptionDraft] {
        let ids = singleSelectID.map { [$0] } ?? multiSelectIDs ?? []
        return ids.compactMap { id in field.options.first { $0.id == id } }
    }
}
