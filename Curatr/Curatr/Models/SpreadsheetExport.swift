import Foundation

/// Spreadsheet Export (CONTEXT.md; #250): a List's Entries as a table, one row per Entry, as the
/// List shows them to its owner — written out as CSV or Excel. Pure: no files, no sharing.
///
/// The columns are Name; Rating and Place (as four columns) only while the List uses them;
/// Favorite; Date added; then one column per live Field in Schema order, Photo Fields left out,
/// since no Photo is exported. A Multi-Select is one column, its Options separated by semicolons,
/// and a Date is `YYYY-MM-DD`.
///
/// Text that a spreadsheet app would read as a formula — starting `=`, `+`, `-` or `@` — is
/// prefixed with an apostrophe, because an editor could plant one for the owner to open.
/// Spreadsheet Import takes the apostrophe off again.
struct SpreadsheetExport {
    let header: [String]
    let rows: [[SpreadsheetCell]]

    /// `calendar` decides which day an Entry was added on: the device's own, by default.
    init(schema: SchemaDraft, entries: [Entry], calendar: Calendar = .current) {
        let fields = schema.fields.filter { $0.type != .photo }
        var header = ["Name"]
        if schema.ratingEnabled {
            header.append("Rating")
        }
        if schema.placesEnabled {
            header += SpreadsheetColumn.placeHeaders
        }
        header += ["Favorite", "Date added"]
        header += fields.map(\.displayName)
        self.header = header

        rows = entries.map { entry in
            var row: [SpreadsheetCell] = [.text(entry.name)]
            if schema.ratingEnabled {
                row.append(entry.rating.map { .rating($0) } ?? .empty)
            }
            if schema.placesEnabled {
                if let place = entry.place {
                    row += [
                        place.name.map(SpreadsheetCell.text) ?? .empty,
                        place.address.map(SpreadsheetCell.text) ?? .empty,
                        .number(place.latitude),
                        .number(place.longitude),
                    ]
                } else {
                    row += [.empty, .empty, .empty, .empty]
                }
            }
            row.append(.text(entry.isFavorite ? "Yes" : "No"))
            row.append(entry.addedAt.map { .text(Self.day($0, in: calendar)) } ?? .empty)
            row += fields.map { field in
                entry.fieldValues[field.id].map { Self.cell(for: $0, in: field) } ?? .empty
            }
            return row
        }
    }

    /// The table as CSV (RFC 4180): comma-separated, CRLF line ends, a field quoted when it holds a
    /// comma, a quote or a line break.
    func csv() -> String {
        ([header.map(SpreadsheetCell.text)] + rows)
            .map { row in row.map { Self.csvField($0.written) }.joined(separator: ",") + "\r\n" }
            .joined()
    }

    /// The table as an Excel workbook (.xlsx), one sheet.
    func xlsx() -> Data {
        XLSXWriter.workbook(rows: [header.map(SpreadsheetCell.text)] + rows)
    }

    private static func cell(for value: FieldValue, in field: FieldDraft) -> SpreadsheetCell {
        func optionName(_ id: FieldOptionDraft.ID) -> String? {
            field.options.first { $0.id == id }?.name
        }
        switch value {
        case let .text(text):
            return .text(text)
        case let .number(number):
            return .number(number)
        case let .date(date):
            return .text(SupabaseEntryRepository.dateOnlyFormatter.string(from: date))
        case let .boolean(boolean):
            return .text(boolean ? "Yes" : "No")
        case let .singleSelect(id):
            return optionName(id).map(SpreadsheetCell.text) ?? .empty
        case let .multiSelect(ids):
            let names = ids.compactMap(optionName)
            return names.isEmpty ? .empty : .text(names.joined(separator: "; "))
        case .photo:
            return .empty
        }
    }

    private static func day(_ date: Date, in calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func csvField(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

/// One cell of an exported table.
enum SpreadsheetCell: Equatable, Sendable {
    case text(String)
    case number(Double)
    /// A Rating, always written to one decimal place.
    case rating(Double)
    case empty

    /// The characters that make a spreadsheet app read a cell as a formula.
    static let formulaPrefixes: Set<Character> = ["=", "+", "-", "@"]

    /// The cell as written: a number in POSIX form, text escaped against formulas.
    var written: String {
        switch self {
        case let .text(text):
            guard let first = text.first, Self.formulaPrefixes.contains(first) else { return text }
            return "'" + text
        case let .number(number):
            return Self.posix(number)
        case let .rating(rating):
            return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rating)
        case .empty:
            return ""
        }
    }

    static func posix(_ number: Double) -> String {
        if number == number.rounded(), abs(number) < 1e15 {
            return String(Int64(number))
        }
        return String(number)
    }
}

/// The columns a Curatr export carries besides Name and the Fields: what Spreadsheet Import
/// matches a file's header against.
enum SpreadsheetColumn {
    static let placeHeaders = ["Place name", "Place address", "Place latitude", "Place longitude"]
}

/// What the export screen and its paywall both say, so neither ever suggests paying is the only
/// way to get your data (ADR-0014).
enum SpreadsheetCopy {
    static let photosNotIncluded =
        "Photos aren't included. A full copy of all your data, Photos too, is always free from Your Data on your Profile."
}
