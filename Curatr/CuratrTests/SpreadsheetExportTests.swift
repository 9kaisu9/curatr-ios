import XCTest
@testable import Curatr

final class SpreadsheetExportTests: XCTestCase {
    private let utc = CalendarDay.utc

    func testAnEntryIsOneRowUnderNameRatingFavoriteDateAddedThenEachFieldInSchemaOrder() {
        var schema = SchemaDraft()
        let cuisineID = schema.addField(type: .text)
        _ = schema.addField(type: .photo)
        let priceID = schema.addField(type: .number)
        rename(&schema, cuisineID, "Cuisine")
        rename(&schema, priceID, "Price")
        let entry = Entry(
            id: EntryID(),
            name: "Padella",
            rating: 9.0,
            isFavorite: true,
            addedAt: date("2026-03-01T22:30:00Z"),
            fieldValues: [cuisineID: .text("Italian"), priceID: .number(2.5)]
        )

        let export = SpreadsheetExport(schema: schema, entries: [entry], calendar: utc)

        XCTAssertEqual(
            export.csv(),
            "Name,Rating,Favorite,Date added,Cuisine,Price\r\nPadella,9.0,Yes,2026-03-01,Italian,2.5\r\n"
        )
    }

    func testAListWithoutRatingsButWithPlacesHasFourPlaceColumnsAndNoRating() {
        var schema = SchemaDraft(ratingEnabled: false, placesEnabled: true)
        let tagsID = schema.addField(type: .multiSelect)
        var tags = schema.field(tagsID)!
        tags.name = "Tags"
        let cosy = FieldOptionDraft(name: "Cosy")
        let retired = FieldOptionDraft(name: "Loud", retired: true)
        let cheap = FieldOptionDraft(name: "Cheap")
        tags.options = [cosy, retired, cheap]
        schema.updateField(tags)
        let deletedFieldID = UUID()
        let viewpoint = Entry(
            id: EntryID(),
            name: "Viewpoint",
            rating: 4.0,
            place: Place(latitude: 51.5, longitude: -0.125, name: nil, address: "1 Hill Rd"),
            addedAt: date("2026-01-02T08:00:00Z"),
            fieldValues: [tagsID: .multiSelect([cheap.id, retired.id]), deletedFieldID: .text("gone")]
        )
        let noPlace = Entry(id: EntryID(), name: "Nowhere", rating: nil, fieldValues: [:])

        let export = SpreadsheetExport(schema: schema, entries: [viewpoint, noPlace], calendar: utc)

        XCTAssertEqual(
            export.csv(),
            "Name,Place name,Place address,Place latitude,Place longitude,Favorite,Date added,Tags\r\n"
                + "Viewpoint,,1 Hill Rd,51.5,-0.125,No,2026-01-02,Cheap; Loud\r\n"
                + "Nowhere,,,,,No,,\r\n"
        )
    }

    func testAPlaceIsLeftOutWhileTheListHasPlacesOff() {
        let schema = SchemaDraft(ratingEnabled: false, placesEnabled: false)
        let entry = Entry(
            id: EntryID(), name: "Padella", rating: 8,
            place: Place(latitude: 1, longitude: 2, name: "Padella"), fieldValues: [:]
        )

        let export = SpreadsheetExport(schema: schema, entries: [entry], calendar: utc)

        XCTAssertEqual(export.header, ["Name", "Favorite", "Date added"])
    }

    func testEveryFieldTypeButPhotoIsWrittenAsText() {
        var schema = SchemaDraft(ratingEnabled: false)
        let visitedID = schema.addField(type: .date)
        let openID = schema.addField(type: .boolean)
        let courseID = schema.addField(type: .singleSelect)
        let photosID = schema.addField(type: .photo)
        var course = schema.field(courseID)!
        let main = FieldOptionDraft(name: "Main")
        course.options = [main]
        schema.updateField(course)
        let entry = Entry(
            id: EntryID(), name: "Padella", rating: nil,
            fieldValues: [
                visitedID: .date(date("2026-03-01T00:00:00Z")),
                openID: .boolean(false),
                courseID: .singleSelect(main.id),
                photosID: .photo([PhotoID()]),
            ]
        )

        let export = SpreadsheetExport(schema: schema, entries: [entry], calendar: utc)

        XCTAssertEqual(export.header.count, 6)
        XCTAssertEqual(export.rows[0].map(\.written).suffix(3), ["2026-03-01", "No", "Main"])
    }

    func testTextAFormulaWouldStartWithIsEscapedButNumbersAreNot() {
        var schema = SchemaDraft(ratingEnabled: false)
        let notesID = schema.addField(type: .text)
        let balanceID = schema.addField(type: .number)
        let entries = ["=HYPERLINK(\"x\")", "+1", "-ish", "@SUM(A1)", "plain"].map { text in
            Entry(id: EntryID(), name: text, rating: nil, fieldValues: [notesID: .text(text), balanceID: .number(-5)])
        }

        let export = SpreadsheetExport(schema: schema, entries: entries, calendar: utc)

        XCTAssertEqual(export.rows.map { $0[0].written }, ["'=HYPERLINK(\"x\")", "'+1", "'-ish", "'@SUM(A1)", "plain"])
        XCTAssertEqual(export.rows.map { $0[3].written }, export.rows.map { $0[0].written })
        XCTAssertEqual(export.rows[0][4].written, "-5")
    }

    func testACSVFieldHoldingACommaQuoteOrLineBreakIsQuoted() {
        let schema = SchemaDraft(ratingEnabled: false)
        let entry = Entry(id: EntryID(), name: "Fish, \"chips\"\nand peas", rating: nil, fieldValues: [:])

        let csv = SpreadsheetExport(schema: schema, entries: [entry], calendar: utc).csv()

        XCTAssertTrue(csv.hasPrefix("Name,Favorite,Date added\r\n\"Fish, \"\"chips\"\"\nand peas\",No,\r\n"))
    }

    func testTheWorkbookIsAZIPOfTheSheetWithEachCellTyped() throws {
        let schema = SchemaDraft()
        let entry = Entry(id: EntryID(), name: "Tom & <Jerry>", rating: 9, fieldValues: [:])

        let export = SpreadsheetExport(schema: schema, entries: [entry], calendar: utc)
        let sheet = XLSXWriter.sheet([export.header.map(SpreadsheetCell.text)] + export.rows)
        let workbook = export.xlsx()

        XCTAssertTrue(sheet.contains(#"<c r="A2" t="inlineStr"><is><t xml:space="preserve">Tom &amp; &lt;Jerry&gt;</t></is></c>"#))
        XCTAssertTrue(sheet.contains(#"<c r="B2" s="1"><v>9</v></c>"#))
        XCTAssertEqual(workbook.prefix(4), Data([0x50, 0x4B, 0x03, 0x04]))
        XCTAssertNotNil(workbook.range(of: Data("xl/worksheets/sheet1.xml".utf8)))
        XCTAssertNotNil(workbook.range(of: Data(sheet.utf8)))
    }

    func testZIPChecksumsAndColumnNamesMatchTheirStandards() {
        XCTAssertEqual(ZIPArchive.crc32(Data("123456789".utf8)), 0xCBF4_3926)
        XCTAssertEqual(["A", "Z", "AA", "AZ", "BA"], [0, 25, 26, 51, 52].map(XLSXWriter.columnName))
    }

    func testAHeldEntryIsExportedForTheOwnerWhoStillSeesIt() {
        let schema = SchemaDraft(ratingEnabled: false)
        var held = Entry(id: EntryID(), name: "Held", rating: nil, fieldValues: [:])
        held.isHeld = true

        let export = SpreadsheetExport(schema: schema, entries: [held], calendar: utc)

        XCTAssertEqual(export.rows.map { $0[0].written }, ["Held"])
    }

    private func rename(_ schema: inout SchemaDraft, _ id: FieldDraft.ID, _ name: String) {
        var field = schema.field(id)!
        field.name = name
        schema.updateField(field)
    }

    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }
}
