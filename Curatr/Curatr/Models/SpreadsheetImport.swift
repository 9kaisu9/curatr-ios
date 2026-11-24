import Foundation

/// Spreadsheet Import (CONTEXT.md; #250): a CSV file read into a List its owner already has. Pure:
/// it reads the file, suggests which column holds what, and lays out what saving would add —
/// nothing is saved here. It never changes the Schema and never adds an Option.
///
/// Every row becomes a new Entry, with no matching against Entries already there. A row is skipped
/// when it has no Name, or a required Field, Rating or Place is missing or can't be read. An
/// optional value that can't be used — a Number outside its bounds, an unknown or retired Option,
/// a Date that can't be read — is left blank and the row kept. Values are never clamped
/// (ADR-0002).
struct SpreadsheetImport: Sendable {
    let header: [String]
    /// The rows under the header, each as long as the header: a short row is padded with blanks,
    /// and cells past the header are dropped.
    let rows: [[String]]

    init(csv: String) throws {
        var table = CSVReader.rows(csv)
        // Rows of nothing but blanks — a trailing line, a spacer — aren't Entries.
        table.removeAll { $0.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
        guard let header = table.first else { throw SpreadsheetImportError.noRows }
        let rows = table.dropFirst().map { row in
            Array((row + Array(repeating: "", count: max(0, header.count - row.count))).prefix(header.count))
        }
        guard !rows.isEmpty else { throw SpreadsheetImportError.noRows }
        self.header = header.map { $0.trimmingCharacters(in: .whitespaces) }
        self.rows = rows
    }

    /// A file as picked: UTF-8, as Curatr and most apps write it, or else Windows Latin-1, as older
    /// Excel writes CSV.
    init(data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else {
            throw SpreadsheetImportError.unreadable
        }
        try self.init(csv: text)
    }

    /// Whether the file carries the columns only a Curatr export has, so the preview can warn that
    /// importing it again duplicates every Entry.
    var looksLikeCuratrExport: Bool {
        let names = Set(header.map(Self.normalized))
        return names.contains("favorite") && names.contains("date added")
    }

    // MARK: Matching columns

    /// What a column can be matched to on `schema`, in the order the matching screen offers them:
    /// Name; Rating and Place only while the List uses them; Favorite; then every Field but a Photo
    /// Field, in Schema order.
    static func targets(in schema: SchemaDraft) -> [SpreadsheetImportTarget] {
        var targets: [SpreadsheetImportTarget] = [.name]
        if schema.ratingEnabled {
            targets.append(.rating)
        }
        if schema.placesEnabled {
            targets += [.placeName, .placeAddress, .placeLatitude, .placeLongitude]
        }
        targets.append(.favorite)
        targets += schema.fields.filter { $0.type != .photo }.map { .field($0.id) }
        return targets
    }

    /// The first required Photo Field, which stops an import outright: a CSV has no Photos, so no
    /// row could ever fill it.
    static func blockingPhotoField(in schema: SchemaDraft) -> FieldDraft? {
        schema.fields.first { $0.type == .photo && $0.isRequired }
    }

    /// Which column holds what, by its header: a Curatr export's own names, a Field's name, or a
    /// common synonym, ignoring case. A column matching nothing, or a target already taken by a
    /// column to its left, is left unmatched — and an unmatched column is ignored.
    func suggestedMapping(for schema: SchemaDraft) -> [Int: SpreadsheetImportTarget] {
        let available = Self.targets(in: schema)
        var mapping: [Int: SpreadsheetImportTarget] = [:]
        for (column, name) in header.enumerated() {
            guard let target = Self.target(named: Self.normalized(name), in: schema, among: available),
                !mapping.values.contains(target)
            else { continue }
            mapping[column] = target
        }
        return mapping
    }

    /// `mapping` with `column` matched to `target` — or unmatched, for `nil`. A target holds one
    /// column at most, so any other column it held is unmatched.
    static func assigning(
        _ target: SpreadsheetImportTarget?,
        to column: Int,
        in mapping: [Int: SpreadsheetImportTarget]
    ) -> [Int: SpreadsheetImportTarget] {
        var mapping = mapping
        if let target {
            for (other, held) in mapping where held == target {
                mapping[other] = nil
            }
        }
        mapping[column] = target
        return mapping
    }

    private static func target(
        named name: String,
        in schema: SchemaDraft,
        among available: [SpreadsheetImportTarget]
    ) -> SpreadsheetImportTarget? {
        let fixed: [String: SpreadsheetImportTarget] = [
            "name": .name,
            "rating": .rating,
            "favorite": .favorite, "favourite": .favorite,
            "place name": .placeName, "place": .placeName,
            "place address": .placeAddress, "address": .placeAddress,
            "place latitude": .placeLatitude, "latitude": .placeLatitude, "lat": .placeLatitude,
            "place longitude": .placeLongitude, "longitude": .placeLongitude, "lng": .placeLongitude,
            "lon": .placeLongitude,
        ]
        let candidates = [
            fixed[name],
            schema.fields.first { $0.type != .photo && normalized($0.displayName) == name }.map { .field($0.id) },
        ]
        return candidates.compactMap { $0 }.first { available.contains($0) }
    }

    private static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).lowercased()
    }

    // MARK: Preview

    /// What saving would do with `mapping` on `schema`: the Entries it would add, the rows it would
    /// skip, and the values it would leave blank. `locale` is the phone's: it decides a Number's
    /// decimal separator when it isn't a point, and which way round an ambiguous date is read.
    func preview(
        schema: SchemaDraft,
        mapping: [Int: SpreadsheetImportTarget],
        locale: Locale = .current
    ) -> SpreadsheetImportPreview {
        let columns = Dictionary(mapping.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
        var reader = RowReader(schema: schema, locale: locale)
        var preview = SpreadsheetImportPreview()
        for (index, row) in rows.enumerated() {
            // Row 1 is the header, as a spreadsheet app numbers it.
            let rowNumber = index + 2
            let outcome = reader.read(row, number: rowNumber, columns: columns)
            switch outcome {
            case let .entry(draft, blanked):
                preview.drafts.append(draft)
                preview.blankedValues += blanked
            case let .skipped(problems):
                preview.skippedRows.append(SpreadsheetImportSkippedRow(row: rowNumber, problems: problems))
            }
        }
        preview.unmatchedOptions = reader.unmatchedOptions
        preview.dateReadings = reader.dateReadings
        return preview
    }
}

enum SpreadsheetImportError: Error, Equatable, LocalizedError {
    /// The file has a header and nothing under it, or nothing at all.
    case noRows
    /// The file isn't text Curatr can read.
    case unreadable

    var errorDescription: String? {
        switch self {
        case .noRows: "This file has no rows to import."
        case .unreadable: "This file can't be read. Save it as CSV and try again."
        }
    }
}

/// What a file's column can hold. A Field is matched by identity, so renaming it mid-import
/// changes nothing.
enum SpreadsheetImportTarget: Hashable, Sendable {
    case name
    case rating
    case favorite
    case placeName
    case placeAddress
    case placeLatitude
    case placeLongitude
    case field(FieldDraft.ID)

    /// How the matching screen and the preview name it.
    func title(in schema: SchemaDraft) -> String {
        switch self {
        case .name: "Name"
        case .rating: "Rating"
        case .favorite: "Favorite"
        case .placeName: "Place name"
        case .placeAddress: "Place address"
        case .placeLatitude: "Place latitude"
        case .placeLongitude: "Place longitude"
        case let .field(id): schema.field(id)?.displayName ?? "Field"
        }
    }
}

/// One value an import can't use, in the row a spreadsheet app numbers it with.
struct SpreadsheetImportProblem: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        /// Nothing there — or, for a required Field, no column matched to it.
        case missing
        /// Something there that can't be read as what its column holds.
        case unreadable
        /// A Number outside its Field's bounds, or a Rating outside 0–10.
        case outOfBounds
        /// A Select value naming no live Option.
        case unknownOption
    }

    let row: Int
    let target: SpreadsheetImportTarget
    let value: String
    let reason: Reason
}

struct SpreadsheetImportSkippedRow: Equatable, Sendable {
    let row: Int
    /// Why: a missing Name, or each required value missing or unreadable.
    let problems: [SpreadsheetImportProblem]
}

/// A date that could be read either way round, and how it was.
struct SpreadsheetImportDateReading: Equatable, Sendable {
    let value: String
    /// The calendar day it was read as, at UTC midnight (`CalendarDay`).
    let day: Date
}

/// What saving an import would do, for the preview to show before anything is saved.
struct SpreadsheetImportPreview: Equatable, Sendable {
    /// The Entries saving adds, in file order.
    var drafts: [EntryDraft] = []
    var skippedRows: [SpreadsheetImportSkippedRow] = []
    /// Optional values left blank in rows that are kept.
    var blankedValues: [SpreadsheetImportProblem] = []
    /// Per Select Field, the values in the file naming no live Option, each once, in file order.
    var unmatchedOptions: [FieldDraft.ID: [String]] = [:]
    /// Each ambiguous date, once, with how the phone's region read it.
    var dateReadings: [SpreadsheetImportDateReading] = []

    /// Whether saving would take the owner past the Entry ceiling, given the room left: if so, the
    /// whole file is refused, never part of it.
    func exceeds(room: Int) -> Bool {
        drafts.count > room
    }
}

// MARK: - Reading rows

/// Reads one row at a time into an Entry, remembering across rows what the preview reports once.
private struct RowReader {
    enum Outcome {
        case entry(EntryDraft, blanked: [SpreadsheetImportProblem])
        case skipped([SpreadsheetImportProblem])
    }

    let schema: SchemaDraft
    let locale: Locale
    let dayFirst: Bool
    var unmatchedOptions: [FieldDraft.ID: [String]] = [:]
    var dateReadings: [SpreadsheetImportDateReading] = []

    init(schema: SchemaDraft, locale: Locale) {
        self.schema = schema
        self.locale = locale
        dayFirst = SpreadsheetValue.readsDayFirst(locale)
    }

    mutating func read(_ row: [String], number: Int, columns: [SpreadsheetImportTarget: Int]) -> Outcome {
        func raw(_ target: SpreadsheetImportTarget) -> String? {
            columns[target].map { row[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        var skips: [SpreadsheetImportProblem] = []
        var blanks: [SpreadsheetImportProblem] = []
        /// Records a value that can't be used: a skip when it's required, else a blank.
        func problem(_ target: SpreadsheetImportTarget, _ value: String, _ reason: SpreadsheetImportProblem.Reason, required: Bool) {
            let problem = SpreadsheetImportProblem(row: number, target: target, value: value, reason: reason)
            if required {
                skips.append(problem)
            } else {
                blanks.append(problem)
            }
        }

        var draft = EntryDraft(schema: schema)

        let name = SpreadsheetValue.text(raw(.name) ?? "")
        if name.isEmpty {
            problem(.name, "", .missing, required: true)
        }
        draft.setName(name)

        if schema.ratingEnabled {
            let required = schema.ratingRequired
            let value = raw(.rating) ?? ""
            if value.isEmpty {
                if required { problem(.rating, "", .missing, required: true) }
            } else if let rating = SpreadsheetValue.number(value, locale: locale) {
                if (0...10).contains(rating) {
                    draft.setRating((rating * 10).rounded() / 10)
                } else {
                    problem(.rating, value, .outOfBounds, required: required)
                }
            } else {
                problem(.rating, value, .unreadable, required: required)
            }
        }

        if schema.placesEnabled {
            let required = schema.placesRequired
            let latitude = raw(.placeLatitude) ?? ""
            let longitude = raw(.placeLongitude) ?? ""
            if latitude.isEmpty, longitude.isEmpty {
                // An address alone gives no Place: nothing is looked up.
                if required { problem(.placeLatitude, "", .missing, required: true) }
            } else if let lat = SpreadsheetValue.number(latitude, locale: locale), (-90...90).contains(lat),
                let lng = SpreadsheetValue.number(longitude, locale: locale), (-180...180).contains(lng)
            {
                let placeName = SpreadsheetValue.text(raw(.placeName) ?? "")
                let address = SpreadsheetValue.text(raw(.placeAddress) ?? "")
                draft.setPlace(Place(
                    latitude: lat,
                    longitude: lng,
                    name: placeName.isEmpty ? nil : placeName,
                    address: address.isEmpty ? nil : address
                ))
            } else {
                problem(.placeLatitude, "\(latitude), \(longitude)", .unreadable, required: required)
            }
        }

        if let value = raw(.favorite), !value.isEmpty {
            if let favorite = SpreadsheetValue.boolean(value) {
                draft.setFavorite(favorite)
            } else {
                problem(.favorite, value, .unreadable, required: false)
            }
        }

        for field in schema.fields where field.type != .photo {
            let target = SpreadsheetImportTarget.field(field.id)
            let value = raw(target) ?? ""
            guard !value.isEmpty else {
                if field.isRequired { problem(target, "", .missing, required: true) }
                continue
            }
            switch read(value, for: field) {
            case let .success(fieldValue):
                draft.setFieldValue(fieldValue, for: field.id)
            case let .failure(failure):
                draft.setFieldValue(failure.partial, for: field.id)
                if failure.partial == nil {
                    problem(target, value, failure.reason, required: field.isRequired)
                } else {
                    // Some of a Multi-Select's Options matched: those are kept, and the rest noted.
                    blanks.append(SpreadsheetImportProblem(row: number, target: target, value: value, reason: failure.reason))
                }
            }
        }

        return skips.isEmpty ? .entry(draft, blanked: blanks) : .skipped(skips)
    }

    private struct Failure: Error {
        let reason: SpreadsheetImportProblem.Reason
        /// What can still be kept: a Multi-Select's matched Options.
        var partial: FieldValue?
    }

    private mutating func read(_ value: String, for field: FieldDraft) -> Result<FieldValue, Failure> {
        switch field.type {
        case .text:
            return .success(.text(SpreadsheetValue.text(value)))
        case .number:
            guard let number = SpreadsheetValue.number(value, locale: locale) else {
                return .failure(Failure(reason: .unreadable))
            }
            if let lower = field.lowerBound, number < lower { return .failure(Failure(reason: .outOfBounds)) }
            if let upper = field.upperBound, number > upper { return .failure(Failure(reason: .outOfBounds)) }
            return .success(.number(number))
        case .date:
            guard let reading = SpreadsheetValue.date(value, dayFirst: dayFirst) else {
                return .failure(Failure(reason: .unreadable))
            }
            if reading.ambiguous, !dateReadings.contains(where: { $0.value == value }) {
                dateReadings.append(SpreadsheetImportDateReading(value: value, day: reading.day))
            }
            return .success(.date(reading.day))
        case .boolean:
            guard let boolean = SpreadsheetValue.boolean(value) else { return .failure(Failure(reason: .unreadable)) }
            return .success(.boolean(boolean))
        case .singleSelect:
            let name = SpreadsheetValue.text(value)
            guard let option = liveOption(named: name, in: field) else {
                noteUnmatched(name, in: field)
                return .failure(Failure(reason: .unknownOption))
            }
            return .success(.singleSelect(option.id))
        case .multiSelect:
            var matched: [FieldOptionDraft.ID] = []
            var anyUnmatched = false
            for part in value.split(separator: ";") {
                let name = SpreadsheetValue.text(String(part).trimmingCharacters(in: .whitespacesAndNewlines))
                guard !name.isEmpty else { continue }
                if let option = liveOption(named: name, in: field) {
                    if !matched.contains(option.id) { matched.append(option.id) }
                } else {
                    anyUnmatched = true
                    noteUnmatched(name, in: field)
                }
            }
            let kept: FieldValue? = matched.isEmpty ? nil : .multiSelect(matched)
            if anyUnmatched || kept == nil {
                return .failure(Failure(reason: .unknownOption, partial: kept))
            }
            return .success(kept!)
        case .photo:
            return .failure(Failure(reason: .unreadable))
        }
    }

    /// A live Option of `field` named `name`, ignoring case. A retired Option is no match: it has
    /// left the picker, and nothing new may select it.
    private func liveOption(named name: String, in field: FieldDraft) -> FieldOptionDraft? {
        field.options.first { !$0.retired && $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    private mutating func noteUnmatched(_ name: String, in field: FieldDraft) {
        if !(unmatchedOptions[field.id] ?? []).contains(name) {
            unmatchedOptions[field.id, default: []].append(name)
        }
    }
}

/// How one cell's text is read as each kind of value.
enum SpreadsheetValue {
    /// Text as the file holds it, less the apostrophe Spreadsheet Export puts before text a
    /// spreadsheet app would read as a formula.
    static func text(_ value: String) -> String {
        guard value.hasPrefix("'"), let second = value.dropFirst().first,
            SpreadsheetCell.formulaPrefixes.contains(second)
        else { return value }
        return String(value.dropFirst())
    }

    /// yes/no, true/false or 1/0, ignoring case.
    static func boolean(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "yes", "true", "1": true
        case "no", "false", "0": false
        default: nil
        }
    }

    /// A plain number — digits, an optional sign, one decimal separator — with a decimal point, or
    /// a decimal comma where `locale` writes one ("2,5" in much of Europe). No grouping separators:
    /// "1,000" can't be told from a decimal comma, and a wrong number saved is worse than one left
    /// blank.
    static func number(_ value: String, locale: Locale) -> Double? {
        let point = /^[+-]?\d+(\.\d+)?$/
        if value.wholeMatch(of: point) != nil {
            return Double(value)
        }
        let comma = /^[+-]?\d+,\d+$/
        guard locale.decimalSeparator == ",", value.wholeMatch(of: comma) != nil else { return nil }
        return Double(value.replacingOccurrences(of: ",", with: "."))
    }

    /// Whether `locale` writes a numeric date day before month, as en_GB's 01/03/2026 does.
    static func readsDayFirst(_ locale: Locale) -> Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "yMd", options: 0, locale: locale) ?? "M/d/y"
        guard let day = format.firstIndex(of: "d"), let month = format.firstIndex(of: "M") else { return false }
        return day < month
    }

    /// A calendar day, at UTC midnight as a Date Field holds it (`CalendarDay`). ISO 8601
    /// (`2026-03-01`, a time after it ignored) is read directly. Day, month and four-digit year
    /// separated by `/`, `.` or `-` is read the only way it can be when one part is over 12, and
    /// otherwise — ambiguous — by `dayFirst`.
    static func date(_ value: String, dayFirst: Bool) -> (day: Date, ambiguous: Bool)? {
        let iso = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T ].*)?$/
        let numeric = /^(\d{1,2})[\/.\-](\d{1,2})[\/.\-](\d{4})$/
        if let match = value.wholeMatch(of: iso), let year = Int(match.1), let month = Int(match.2), let day = Int(match.3) {
            return calendarDay(year: year, month: month, day: day).map { ($0, false) }
        }
        guard let match = value.wholeMatch(of: numeric), let first = Int(match.1), let second = Int(match.2),
            let year = Int(match.3)
        else { return nil }
        let (day, month): (Int, Int)
        let ambiguous: Bool
        if first > 12 {
            (day, month, ambiguous) = (first, second, false)
        } else if second > 12 {
            (day, month, ambiguous) = (second, first, false)
        } else {
            (day, month) = dayFirst ? (first, second) : (second, first)
            ambiguous = first != second
        }
        return calendarDay(year: year, month: month, day: day).map { ($0, ambiguous) }
    }

    /// The day, or `nil` when there's no such day — 31 February.
    private static func calendarDay(year: Int, month: Int, day: Int) -> Date? {
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = CalendarDay.utc.date(from: components) else { return nil }
        let back = CalendarDay.utc.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day ? date : nil
    }
}

/// Reads CSV (RFC 4180, leniently): quoted fields may hold separators, quotes and line breaks;
/// lines may end CRLF or LF; a leading byte-order mark is dropped. The separator is a comma, or a
/// semicolon when the first line has semicolons and no commas, as Excel writes CSV where a comma
/// is the decimal separator.
enum CSVReader {
    static func rows(_ text: String) -> [[String]] {
        var text = Substring(text)
        if text.first == "\u{FEFF}" {
            text = text.dropFirst()
        }
        let firstLine = text.prefix { !$0.isNewline }
        let separator: Character = !firstLine.contains(",") && firstLine.contains(";") ? ";" : ","

        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = text.startIndex
        var fieldStarted = false
        while index < text.endIndex {
            let character = text[index]
            if inQuotes {
                if character == "\"" {
                    let next = text.index(after: index)
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        index = next
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(character)
                }
            } else if character == "\"", field.isEmpty {
                inQuotes = true
                fieldStarted = true
            } else if character == separator {
                row.append(field)
                field = ""
                fieldStarted = true
            } else if character.isNewline {
                // "\r\n" is one Character in Swift, so either line ending lands here once.
                row.append(field)
                rows.append(row)
                row = []
                field = ""
                fieldStarted = false
            } else {
                field.append(character)
                fieldStarted = true
            }
            index = text.index(after: index)
        }
        if fieldStarted || !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }
}
