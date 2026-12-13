import SwiftUI

/// Export to Spreadsheet (#250): the List's Entries, as its owner sees them, as a CSV or Excel
/// file through the system share sheet — the one native piece, which Curatr can't draw itself
/// (ADR-0012). Both files are written on opening, so either share is one tap. No Photos, and the
/// screen says so, pointing to Your Data for a full copy, which is free.
struct SpreadsheetExportView: View {
    let listName: String
    let schema: SchemaDraft
    let entries: [Entry]

    @Environment(\.dismiss) private var dismiss
    @State private var files: Files?
    @State private var errorMessage: String?

    private struct Files {
        let csv: URL
        let xlsx: URL
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Export to Spreadsheet", onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                        Text(entries.count == 1 ? "1 Entry" : "\(entries.count) Entries")
                            .curatrText(.sectionTitle)
                        Text("One row for each Entry in \(listName): its Name, \(columnsLine), Favorite, the date it was added, and every Field.")
                            .curatrText(.secondary)
                    }
                    CuratrCard {
                        Label {
                            Text(SpreadsheetCopy.photosNotIncluded)
                                .curatrText(.body)
                                .accessibilityIdentifier("export-photos-note")
                        } icon: {
                            Image(systemName: "photo")
                                .foregroundStyle(CuratrColor.text)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let files {
                        VStack(spacing: CuratrSpacing.medium) {
                            shareButton("Export as CSV", file: files.csv)
                            shareButton("Export as Excel", file: files.xlsx)
                        }
                    } else if errorMessage == nil {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .task { writeFiles() }
        .curatrErrorDialog("Couldn't export", message: $errorMessage)
    }

    /// Rating and Place, only while the List uses them.
    private var columnsLine: String {
        switch (schema.ratingEnabled, schema.placesEnabled) {
        case (true, true): "Rating, Place"
        case (true, false): "Rating"
        case (false, true): "Place"
        case (false, false): "no Rating or Place"
        }
    }

    private func shareButton(_ title: String, file: URL) -> some View {
        ShareLink(item: file) {
            Label(title, systemImage: "square.and.arrow.up")
                .curatrText(.button, color: CuratrColor.onButton)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .curatrShape(.pill, fill: CuratrColor.button, border: CuratrColor.buttonBorder, elevation: .pressable)
        }
        .buttonStyle(.curatr)
    }

    /// Writes both files into a folder of their own under the temporary directory, named after the
    /// List, so the share sheet offers them under that name.
    private func writeFiles() {
        guard files == nil else { return }
        let export = SpreadsheetExport(schema: schema, entries: entries)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpreadsheetExport", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let name = Self.fileName(for: listName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let csv = folder.appendingPathComponent("\(name).csv")
            let xlsx = folder.appendingPathComponent("\(name).xlsx")
            // A byte-order mark, so Excel reads the CSV as UTF-8 rather than guessing.
            try (Data([0xEF, 0xBB, 0xBF]) + Data(export.csv().utf8)).write(to: csv)
            try export.xlsx().write(to: xlsx)
            files = Files(csv: csv, xlsx: xlsx)
        } catch {
            errorMessage = "Couldn't write the files. Free up some space and try again."
        }
    }

    /// The List's Name, less the characters a file name can't hold.
    static func fileName(for listName: String) -> String {
        let cleaned = listName
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters))
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Curatr List" : cleaned
    }
}
