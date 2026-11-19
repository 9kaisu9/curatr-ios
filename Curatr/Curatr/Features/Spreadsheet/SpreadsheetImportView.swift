import SwiftUI
import UniformTypeIdentifiers

/// Import from Spreadsheet (#250): a CSV file into a List its owner already has. Pick a file,
/// match its columns, preview, confirm — nothing is saved until then, and then all at once. The
/// result screen can undo exactly what it added, until it's left. A List with a required Photo
/// Field can't import at all, since a CSV has no Photos.
///
/// The file picker is the system's, which Curatr can't draw itself (ADR-0012).
struct SpreadsheetImportView: View {
    let listID: ListID
    let schema: SchemaDraft
    let entryRepository: EntryRepository
    /// After the import is saved or undone, so the List reloads.
    let onChanged: () -> Void

    private enum Step {
        case choosing
        case matching(SpreadsheetImport, [Int: SpreadsheetImportTarget])
        case previewing(SpreadsheetImport, [Int: SpreadsheetImportTarget], SpreadsheetImportPreview, room: Int)
        case saving
        case imported([EntryID])
        case undone(Int)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.choosing
    @State private var isPicking = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Import from Spreadsheet", onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    content
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            switch result {
            case let .success(url): read(url)
            case .failure: errorMessage = SpreadsheetImportError.unreadable.localizedDescription
            }
        }
        .curatrErrorDialog("Couldn't import", message: $errorMessage)
    }

    @ViewBuilder
    private var content: some View {
        if let blocking = SpreadsheetImport.blockingPhotoField(in: schema) {
            blocked(by: blocking)
        } else {
            switch step {
            case .choosing:
                choosing
            case let .matching(file, mapping):
                matching(file, mapping)
            case let .previewing(file, mapping, preview, room):
                previewing(file, mapping, preview, room: room)
            case .saving:
                ProgressView("Importing…")
                    .frame(maxWidth: .infinity)
            case let .imported(ids):
                imported(ids)
            case let .undone(count):
                undone(count)
            }
        }
    }

    // MARK: Steps

    private func blocked(by field: FieldDraft) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("This List can't import from a spreadsheet")
                .curatrText(.sectionTitle)
                .accessibilityIdentifier("import-blocked")
            Text("Every Entry here needs a Photo in \(field.displayName), and a spreadsheet has no Photos. Make \(field.displayName) optional in Edit List, then import.")
                .curatrText(.secondary)
            CuratrPillButton(title: "OK", fillWidth: true) { dismiss() }
        }
    }

    private var choosing: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Add Entries from a CSV file")
                .curatrText(.sectionTitle)
            Text("Each row becomes a new Entry. You'll match the file's columns to this List's Name, Rating, Place, Favorite and Fields, and see what will be added before anything is saved.")
                .curatrText(.secondary)
            Text("Photos can't be imported, and nothing about this List's Fields or Options changes.")
                .curatrText(.secondary)
            CuratrPillButton(title: "Choose a CSV File", fillWidth: true, action: choose)
                .padding(.top, CuratrSpacing.small)
        }
    }

    private func matching(_ file: SpreadsheetImport, _ mapping: [Int: SpreadsheetImportTarget]) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Match the columns")
                .curatrText(.sectionTitle)
            Text("Columns left on Ignore aren't imported.")
                .curatrText(.secondary)
            ForEach(Array(file.header.enumerated()), id: \.offset) { column, name in
                columnRow(file, mapping, column: column, name: name)
            }
            if !mapping.values.contains(.name) {
                Text("Match a column to Name: every Entry needs one.")
                    .curatrText(.secondary, color: CuratrColor.error)
            }
            CuratrPillButton(title: "Preview", fillWidth: true) { preview(file, mapping) }
                .disabled(!mapping.values.contains(.name) || isWorking)
                .padding(.top, CuratrSpacing.small)
        }
    }

    private func columnRow(_ file: SpreadsheetImport, _ mapping: [Int: SpreadsheetImportTarget], column: Int, name: String) -> some View {
        let target = mapping[column]
        let sample = file.rows.lazy.map { $0[column] }.first { !$0.isEmpty }
        let items = [CuratrMenuItem("Ignore", isSelected: target == nil) {
            step = .matching(file, SpreadsheetImport.assigning(nil, to: column, in: mapping))
        }] + SpreadsheetImport.targets(in: schema).map { option in
            CuratrMenuItem(option.title(in: schema), isSelected: target == option) {
                step = .matching(file, SpreadsheetImport.assigning(option, to: column, in: mapping))
            }
        }
        return CuratrCard {
            HStack(spacing: CuratrSpacing.medium) {
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    Text(name.isEmpty ? "Column \(column + 1)" : name)
                        .curatrText(.rowTitle)
                    if let sample {
                        Text(sample)
                            .curatrText(.caption)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: CuratrSpacing.small)
                CuratrMenu(items: items) {
                    HStack(spacing: CuratrSpacing.xs) {
                        Text(target?.title(in: schema) ?? "Ignore")
                            .curatrText(.control, color: target == nil ? CuratrColor.secondaryText : CuratrColor.text)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(CuratrColor.secondaryText)
                    }
                    .padding(.horizontal, CuratrSpacing.medium)
                    .frame(minHeight: 36)
                    .curatrPillShape()
                }
                .accessibilityLabel("\(name.isEmpty ? "Column \(column + 1)" : name) imports as")
                .accessibilityValue(target?.title(in: schema) ?? "Ignore")
            }
        }
    }

    private func previewing(
        _ file: SpreadsheetImport,
        _ mapping: [Int: SpreadsheetImportTarget],
        _ preview: SpreadsheetImportPreview,
        room: Int
    ) -> some View {
        let refused = preview.exceeds(room: room)
        return VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            Text("Preview")
                .curatrText(.sectionTitle)
            totals(preview)
            if refused {
                notice(
                    "This file has \(entries(preview.drafts.count)), and you have room for \(room) more. Nothing will be imported. Remove some rows, or delete Entries you no longer need, and try again.",
                    isWarning: true,
                    identifier: "import-refused"
                )
            }
            if file.looksLikeCuratrExport {
                notice(
                    "This looks like a Curatr export. Every row becomes a new Entry, so any already in this List will be here twice.",
                    isWarning: true,
                    identifier: "import-duplicate-warning"
                )
            }
            ForEach(details(preview), id: \.self) { line in
                notice(line, isWarning: false, identifier: nil)
            }
            if !preview.drafts.isEmpty {
                Text("How the first rows will be saved")
                    .curatrText(.rowTitle)
                ForEach(Array(preview.drafts.prefix(3).enumerated()), id: \.offset) { _, draft in
                    sampleCard(draft)
                }
            }
            CuratrPillButton(title: "Import \(entries(preview.drafts.count))", fillWidth: true) { save(preview.drafts) }
                .disabled(preview.drafts.isEmpty || refused || isWorking)
            CuratrPillButton(title: "Back to Columns", filled: false, fillWidth: true) { step = .matching(file, mapping) }
        }
    }

    private func totals(_ preview: SpreadsheetImportPreview) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                total(entries(preview.drafts.count) + " to add", identifier: "import-total-added")
                total(preview.skippedRows.count == 1 ? "1 row skipped" : "\(preview.skippedRows.count) rows skipped", identifier: "import-total-skipped")
                total(preview.blankedValues.count == 1 ? "1 value left blank" : "\(preview.blankedValues.count) values left blank", identifier: "import-total-blank")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func total(_ text: String, identifier: String) -> some View {
        Text(text)
            .curatrText(.body)
            .accessibilityIdentifier(identifier)
    }

    /// Why rows are skipped and values left blank, which Select values matched no Option, and how
    /// an ambiguous date was read.
    private func details(_ preview: SpreadsheetImportPreview) -> [String] {
        var lines: [String] = []
        let skipped = preview.skippedRows.prefix(5).map { row in
            "Row \(row.row): " + row.problems.map(describe).joined(separator: ", ")
        }
        if !skipped.isEmpty {
            let more = preview.skippedRows.count > 5 ? " (and \(preview.skippedRows.count - 5) more)" : ""
            lines.append("Skipped\(more):\n" + skipped.joined(separator: "\n"))
        }
        for field in schema.fields {
            guard let values = preview.unmatchedOptions[field.id], !values.isEmpty else { continue }
            lines.append("\(field.displayName): \(values.map { "\u{201C}\($0)\u{201D}" }.joined(separator: ", ")) matched no Option, so left blank.")
        }
        let otherBlanks = preview.blankedValues.filter { $0.reason != .unknownOption }
        if !otherBlanks.isEmpty {
            let shown = otherBlanks.prefix(5).map { "Row \($0.row): " + describe($0) }
            let more = otherBlanks.count > 5 ? " (and \(otherBlanks.count - 5) more)" : ""
            lines.append("Left blank\(more):\n" + shown.joined(separator: "\n"))
        }
        if !preview.dateReadings.isEmpty {
            let readings = preview.dateReadings.prefix(5).map { "\($0.value) as \(CalendarDay.formatted($0.day))" }
            lines.append("Dates that could be read either way follow your region: " + readings.joined(separator: ", ") + ".")
        }
        return lines
    }

    private func describe(_ problem: SpreadsheetImportProblem) -> String {
        let name = problem.target == .placeLatitude ? "Place" : problem.target.title(in: schema)
        switch problem.reason {
        case .missing: return "no \(name)"
        case .unreadable: return "\(name) \u{201C}\(problem.value)\u{201D} can't be read"
        case .outOfBounds: return "\(name) \(problem.value) is out of range"
        case .unknownOption: return "\(name) \u{201C}\(problem.value)\u{201D} matched no Option"
        }
    }

    private func notice(_ text: String, isWarning: Bool, identifier: String?) -> some View {
        CuratrCard(borderColor: isWarning ? CuratrColor.error : CuratrColor.border) {
            Text(text)
                .curatrText(.secondary, color: isWarning ? CuratrColor.error : CuratrColor.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(identifier ?? "")
        }
    }

    private func sampleCard(_ draft: EntryDraft) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                HStack {
                    Text(draft.trimmedName)
                        .curatrText(.rowTitle)
                    if draft.isFavorite {
                        Image(systemName: FavoriteMark.glyph)
                            .foregroundStyle(FavoriteMark.color)
                            .accessibilityLabel("Favorite")
                    }
                    Spacer()
                    if let rating = draft.rating, schema.ratingEnabled {
                        Text(rating.formatted(.number.precision(.fractionLength(1))))
                            .curatrText(.control)
                    }
                }
                if let place = draft.place {
                    Text(place.title)
                        .curatrText(.caption)
                }
                ForEach(schema.fields.filter { $0.type != .photo }) { field in
                    if let text = draft.fieldValue(for: field.id)?.value?.displayText(in: field) {
                        Text("\(field.displayName): \(text)")
                            .curatrText(.caption)
                            .lineLimit(2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func imported(_ ids: [EntryID]) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Imported \(entries(ids.count))")
                .curatrText(.sectionTitle)
                .accessibilityIdentifier("import-result")
            Text("They're in this List now. Undo Import removes exactly these, and is here until you leave this screen.")
                .curatrText(.secondary)
            CuratrPillButton(title: "Done", fillWidth: true) { dismiss() }
                .padding(.top, CuratrSpacing.small)
            CuratrPillButton(title: "Undo Import", filled: false, fillWidth: true) { undo(ids) }
                .disabled(isWorking)
        }
    }

    private func undone(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Import undone")
                .curatrText(.sectionTitle)
                .accessibilityIdentifier("import-undone")
            Text("The \(entries(count)) just imported are gone. Nothing else in this List changed.")
                .curatrText(.secondary)
            CuratrPillButton(title: "Done", fillWidth: true) { dismiss() }
        }
    }

    private func entries(_ count: Int) -> String {
        count == 1 ? "1 Entry" : "\(count) Entries"
    }

    // MARK: Actions

    private func choose() {
        #if DEBUG
        // A UI test can't drive the system's file picker, so `-fakeSpreadsheetCSV <base64>` stands in
        // for the file it would pick — base64, since a launch argument loses its line breaks.
        if let encoded = UserDefaults.standard.string(forKey: "fakeSpreadsheetCSV"), let data = Data(base64Encoded: encoded) {
            open(data)
            return
        }
        #endif
        isPicking = true
    }

    private func read(_ url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            open(try Data(contentsOf: url))
        } catch {
            errorMessage = SpreadsheetImportError.unreadable.localizedDescription
        }
    }

    private func open(_ data: Data) {
        do {
            let file = try SpreadsheetImport(data: data)
            step = .matching(file, file.suggestedMapping(for: schema))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Lays the file out against the Schema, and asks how much room the owner has left, so a file
    /// that won't fit is refused before anything is saved.
    private func preview(_ file: SpreadsheetImport, _ mapping: [Int: SpreadsheetImportTarget]) {
        run {
            let room = try await entryRepository.spreadsheetImportRoom(listID: listID)
            let preview = file.preview(schema: schema, mapping: mapping)
            step = .previewing(file, mapping, preview, room: room)
        }
    }

    private func save(_ drafts: [EntryDraft]) {
        let previous = step
        step = .saving
        run(restoring: previous) {
            let ids = try await entryRepository.importEntries(drafts, to: listID)
            step = .imported(ids)
            onChanged()
        }
    }

    private func undo(_ ids: [EntryID]) {
        run {
            try await entryRepository.undoImport(ids, from: listID)
            step = .undone(ids.count)
            onChanged()
        }
    }

    /// Runs `work`, showing any failure — and, if given, putting `previous` back so a failed save
    /// returns to the preview it came from.
    private func run(restoring previous: Step? = nil, _ work: @escaping () async throws -> Void) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await work()
            } catch {
                if let previous { step = previous }
                errorMessage = error.localizedDescription
            }
        }
    }
}
