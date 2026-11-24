import XCTest
@testable import Curatr

final class SpreadsheetImportTests: XCTestCase {
    private let uk = Locale(identifier: "en_GB")
    private let us = Locale(identifier: "en_US")

    // MARK: Reading the file

    func testAQuotedFieldMayHoldCommasQuotesAndLineBreaks() throws {
        let file = try SpreadsheetImport(csv: "\u{FEFF}Name,Notes\r\n\"Fish, chips\",\"Said \"\"wow\"\"\ntwice\"\nPadella,\n\n")

        XCTAssertEqual(file.header, ["Name", "Notes"])
        XCTAssertEqual(file.rows, [["Fish, chips", "Said \"wow\"\ntwice"], ["Padella", ""]])
    }

    func testAFileSeparatedBySemicolonsIsReadToo() throws {
        let file = try SpreadsheetImport(csv: "Name;Price\nPadella;2,5\n")

        XCTAssertEqual(file.rows, [["Padella", "2,5"]])
    }

    func testAFileWithNoRowsUnderItsHeaderIsRefused() {
        XCTAssertThrowsError(try SpreadsheetImport(csv: "Name,Rating\n")) { error in
            XCTAssertEqual(error as? SpreadsheetImportError, .noRows)
        }
    }

    // MARK: Matching columns

    func testColumnsAreMatchedByNameAndAnUnknownOneIsIgnored() throws {
        let (schema, ids) = restaurants()
        let file = try SpreadsheetImport(
            csv: "name,RATING,Favourite,Place name,Place address,Place latitude,Place longitude,Date added,cuisine,Mood\nx,1,yes,,,1,2,,,\n"
        )

        let mapping = file.suggestedMapping(for: schema)

        XCTAssertEqual(mapping, [
            0: .name, 1: .rating, 2: .favorite, 3: .placeName, 4: .placeAddress,
            5: .placeLatitude, 6: .placeLongitude, 8: .field(ids.cuisine),
        ])
    }

    func testRatingAndPlaceAreNotOfferedWhileTheListHasThemOff() {
        var schema = SchemaDraft(ratingEnabled: false, placesEnabled: false)
        let photosID = schema.addField(type: .photo)
        let notesID = schema.addField(type: .text)

        let targets = SpreadsheetImport.targets(in: schema)

        XCTAssertEqual(targets, [.name, .favorite, .field(notesID)])
        XCTAssertFalse(targets.contains(.field(photosID)))
    }

    func testTheFileLooksLikeACuratrExportWhenItCarriesFavoriteAndDateAdded() throws {
        XCTAssertTrue(try SpreadsheetImport(csv: "Name,Favorite,Date added\nx,No,\n").looksLikeCuratrExport)
        XCTAssertFalse(try SpreadsheetImport(csv: "Name,Favorite\nx,No\n").looksLikeCuratrExport)
    }

    // MARK: Rows

    func testARowBecomesAnEntryWithEveryValueItCanUse() throws {
        let (schema, ids) = restaurants()
        let file = try SpreadsheetImport(csv: "Name,Rating,Favorite,Cuisine,Price\nPadella,8.46,true,Italian,2\n")

        let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

        XCTAssertEqual(preview.drafts.count, 1)
        let draft = preview.drafts[0]
        XCTAssertEqual(draft.name, "Padella")
        XCTAssertEqual(draft.rating, 8.5)
        XCTAssertTrue(draft.isFavorite)
        XCTAssertEqual(draft.fieldValue(for: ids.cuisine)?.value, .text("Italian"))
        XCTAssertEqual(draft.fieldValue(for: ids.price)?.value, .number(2))
        XCTAssertEqual(draft.validate(against: schema), [])
        XCTAssertTrue(preview.skippedRows.isEmpty)
        XCTAssertTrue(preview.blankedValues.isEmpty)
    }

    func testARowWithNoNameIsSkipped() throws {
        let (schema, _) = restaurants()
        let file = try SpreadsheetImport(csv: "Name,Cuisine\n  ,Italian\nPadella,\n")

        let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

        XCTAssertEqual(preview.drafts.map(\.name), ["Padella"])
        XCTAssertEqual(preview.skippedRows, [
            SpreadsheetImportSkippedRow(row: 2, problems: [.init(row: 2, target: .name, value: "", reason: .missing)]),
        ])
    }

    /// One optional and one required Field of each Type, with a value it can't use: the optional one
    /// is left blank and the row kept, the required one skips the row.
    func testAValueAFieldCantUseIsLeftBlankWhenOptionalAndSkipsTheRowWhenRequired() throws {
        let cases: [(FieldType, String, SpreadsheetImportProblem.Reason)] = [
            (.number, "lots", .unreadable),
            (.number, "5", .outOfBounds),
            (.date, "next Tuesday", .unreadable),
            (.date, "31/02/2026", .unreadable),
            (.boolean, "maybe", .unreadable),
            (.singleSelect, "Spicy", .unknownOption),
            (.singleSelect, "Retired", .unknownOption),
            (.multiSelect, "Spicy; Retired", .unknownOption),
        ]
        for (type, value, reason) in cases {
            for required in [false, true] {
                var schema = SchemaDraft(ratingEnabled: false)
                let fieldID = schema.addField(type: type)
                update(&schema, fieldID) { field in
                    field.name = "F"
                    field.isRequired = required
                    field.lowerBound = 1
                    field.upperBound = 4
                    field.options = [FieldOptionDraft(name: "Mild"), FieldOptionDraft(name: "Retired", retired: true)]
                }
                let file = try SpreadsheetImport(csv: "Name,F\nPadella,\"\(value)\"\n")

                let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

                let problem = SpreadsheetImportProblem(row: 2, target: .field(fieldID), value: value, reason: reason)
                let label = "\(type) \(value) required: \(required)"
                if required {
                    XCTAssertEqual(preview.drafts.count, 0, label)
                    XCTAssertEqual(preview.skippedRows, [SpreadsheetImportSkippedRow(row: 2, problems: [problem])], label)
                } else {
                    XCTAssertEqual(preview.drafts.count, 1, label)
                    XCTAssertNil(preview.drafts.first?.fieldValue(for: fieldID)?.value, label)
                    XCTAssertEqual(preview.blankedValues, [problem], label)
                }
            }
        }
    }

    func testARequiredFieldWithNoValueOrNoColumnSkipsTheRowButAnOptionalOneIsJustEmpty() throws {
        for type in [FieldType.text, .number, .date, .boolean, .singleSelect, .multiSelect] {
            var schema = SchemaDraft(ratingEnabled: false)
            let requiredID = schema.addField(type: type)
            let unmappedID = schema.addField(type: type)
            let optionalID = schema.addField(type: type)
            update(&schema, requiredID) { $0.name = "Required"; $0.isRequired = true; $0.options = [FieldOptionDraft(name: "A")] }
            update(&schema, unmappedID) { $0.name = "Elsewhere"; $0.isRequired = true; $0.options = [FieldOptionDraft(name: "A")] }
            update(&schema, optionalID) { $0.name = "Optional"; $0.options = [FieldOptionDraft(name: "A")] }
            let file = try SpreadsheetImport(csv: "Name,Required,Optional\nPadella,,\n")

            let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

            XCTAssertEqual(preview.skippedRows.first?.problems, [
                .init(row: 2, target: .field(requiredID), value: "", reason: .missing),
                .init(row: 2, target: .field(unmappedID), value: "", reason: .missing),
            ], "\(type)")
            XCTAssertTrue(preview.blankedValues.isEmpty, "\(type)")
        }
    }

    func testEachFieldTypeReadsWhatItCan() throws {
        var schema = SchemaDraft(ratingEnabled: false)
        let notes = schema.addField(type: .text)
        let price = schema.addField(type: .number)
        let visited = schema.addField(type: .date)
        let open = schema.addField(type: .boolean)
        let course = schema.addField(type: .singleSelect)
        let tags = schema.addField(type: .multiSelect)
        let main = FieldOptionDraft(name: "Main")
        let cosy = FieldOptionDraft(name: "Cosy")
        let cheap = FieldOptionDraft(name: "Cheap")
        update(&schema, notes) { $0.name = "Notes" }
        update(&schema, price) { $0.name = "Price" }
        update(&schema, visited) { $0.name = "Visited" }
        update(&schema, open) { $0.name = "Open" }
        update(&schema, course) { $0.name = "Course"; $0.options = [main] }
        update(&schema, tags) { $0.name = "Tags"; $0.options = [cosy, cheap] }
        let file = try SpreadsheetImport(
            csv: "Name,Notes,Price,Visited,Open,Course,Tags\n'=Padella,'-ish,\"2,5\",2026-03-01,No,main,cheap; COSY; cheap\n"
        )

        let draft = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: Locale(identifier: "de_DE")).drafts[0]

        XCTAssertEqual(draft.name, "=Padella")
        XCTAssertEqual(draft.fieldValue(for: notes)?.value, .text("-ish"))
        XCTAssertEqual(draft.fieldValue(for: price)?.value, .number(2.5))
        XCTAssertEqual(draft.fieldValue(for: visited)?.value, .date(day(2026, 3, 1)))
        XCTAssertEqual(draft.fieldValue(for: open)?.value, .boolean(false))
        XCTAssertEqual(draft.fieldValue(for: course)?.value, .singleSelect(main.id))
        XCTAssertEqual(draft.fieldValue(for: tags)?.value, .multiSelect([cheap.id, cosy.id]))
    }

    func testAMultiSelectKeepsTheOptionsThatMatchAndReportsTheRest() throws {
        var schema = SchemaDraft(ratingEnabled: false)
        let tags = schema.addField(type: .multiSelect)
        let cosy = FieldOptionDraft(name: "Cosy")
        update(&schema, tags) { $0.name = "Tags"; $0.options = [cosy] }
        let file = try SpreadsheetImport(csv: "Name,Tags\nA,Cosy;Loud\nB,Loud;Spicy\n")

        let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

        XCTAssertEqual(preview.drafts.map { $0.fieldValue(for: tags)?.value }, [.multiSelect([cosy.id]), nil])
        XCTAssertEqual(preview.unmatchedOptions, [tags: ["Loud", "Spicy"]])
        XCTAssertEqual(preview.blankedValues.map(\.row), [2, 3])
    }

    func testARatingIsReadFrom0To10AndRoundedToOneDecimal() throws {
        for required in [false, true] {
            var schema = SchemaDraft(ratingEnabled: true)
            schema.setRatingRequired(required)
            let file = try SpreadsheetImport(csv: "Name,Rating\nA,0\nB,9.96\nC,10.5\nD,great\nE,\n")

            let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

            if required {
                XCTAssertEqual(preview.drafts.map(\.rating), [0, 10])
                XCTAssertEqual(preview.skippedRows.map { $0.problems[0].reason }, [.outOfBounds, .unreadable, .missing])
            } else {
                XCTAssertEqual(preview.drafts.map(\.rating), [0, 10, nil, nil, nil])
                XCTAssertEqual(preview.blankedValues.map(\.reason), [.outOfBounds, .unreadable])
            }
        }
    }

    func testAPlaceNeedsLatitudeAndLongitudeAndTakesANameAndAddressWhenThere() throws {
        for required in [false, true] {
            var schema = SchemaDraft(ratingEnabled: false, placesEnabled: true)
            schema.setPlacesRequired(required)
            let file = try SpreadsheetImport(csv: """
                Name,Place name,Place address,Place latitude,Place longitude
                Pinned,,,51.5,-0.12
                Named,Padella,6 Southwark St,51.505,-0.09
                AddressOnly,,6 Southwark St,,
                OffTheMap,,,95,0
                Half,,,51.5,

                """)

            let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

            let places = [
                Place(latitude: 51.5, longitude: -0.12),
                Place(latitude: 51.505, longitude: -0.09, name: "Padella", address: "6 Southwark St"),
            ]
            if required {
                XCTAssertEqual(preview.drafts.map(\.place), places)
                XCTAssertEqual(preview.skippedRows.map(\.row), [4, 5, 6])
                XCTAssertEqual(preview.skippedRows.map { $0.problems[0].reason }, [.missing, .unreadable, .unreadable])
            } else {
                XCTAssertEqual(preview.drafts.map(\.place), places + [nil, nil, nil])
                XCTAssertEqual(preview.blankedValues.map(\.row), [5, 6])
            }
        }
    }

    func testFavoriteReadsYesNoTrueFalseOrOneZero() throws {
        let schema = SchemaDraft(ratingEnabled: false)
        let file = try SpreadsheetImport(csv: "Name,Favorite\nA,Yes\nB,no\nC,TRUE\nD,false\nE,1\nF,0\nG,\nH,sure\n")

        let preview = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)

        XCTAssertEqual(preview.drafts.map(\.isFavorite), [true, false, true, false, true, false, false, false])
        XCTAssertEqual(preview.blankedValues, [.init(row: 9, target: .favorite, value: "sure", reason: .unreadable)])
    }

    func testAnAmbiguousDateFollowsThePhonesRegionAndThePreviewSaysHowItWasRead() throws {
        var schema = SchemaDraft(ratingEnabled: false)
        let visited = schema.addField(type: .date)
        update(&schema, visited) { $0.name = "Visited" }
        let file = try SpreadsheetImport(csv: "Name,Visited\nA,03/04/2026\nB,25/04/2026\nC,04/25/2026\nD,05.05.2026\nE,2026-04-03T10:00:00Z\n")

        let inUK = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk)
        let inUS = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: us)

        XCTAssertEqual(inUK.drafts.map { $0.fieldValue(for: visited)?.value }, [
            .date(day(2026, 4, 3)), .date(day(2026, 4, 25)), .date(day(2026, 4, 25)), .date(day(2026, 5, 5)), .date(day(2026, 4, 3)),
        ])
        XCTAssertEqual(inUS.drafts.first?.fieldValue(for: visited)?.value, .date(day(2026, 3, 4)))
        XCTAssertEqual(inUK.dateReadings, [SpreadsheetImportDateReading(value: "03/04/2026", day: day(2026, 4, 3))])
        XCTAssertEqual(inUS.dateReadings, [SpreadsheetImportDateReading(value: "03/04/2026", day: day(2026, 3, 4))])
    }

    func testADecimalCommaIsReadOnlyWhereThePhonesRegionWritesOne() {
        let us = Locale(identifier: "en_US")
        let germany = Locale(identifier: "de_DE")

        XCTAssertEqual(SpreadsheetValue.number("2.5", locale: us), 2.5)
        XCTAssertEqual(SpreadsheetValue.number("-3", locale: us), -3)
        XCTAssertNil(SpreadsheetValue.number("2,5", locale: us), "a comma in the US is a thousands separator, never 25")
        XCTAssertNil(SpreadsheetValue.number("1,000", locale: us))
        XCTAssertEqual(SpreadsheetValue.number("2,5", locale: germany), 2.5)
        XCTAssertNil(SpreadsheetValue.number("1.000,5", locale: germany))
        XCTAssertNil(SpreadsheetValue.number("nan", locale: us))
        XCTAssertNil(SpreadsheetValue.number("inf", locale: us))
    }

    // MARK: Matching changes, and what refuses an import

    func testMatchingAColumnToATargetAnotherColumnHeldUnmatchesThatOne() {
        let mapping: [Int: SpreadsheetImportTarget] = [0: .name, 1: .rating]

        XCTAssertEqual(SpreadsheetImport.assigning(.name, to: 2, in: mapping), [1: .rating, 2: .name])
        XCTAssertEqual(SpreadsheetImport.assigning(nil, to: 1, in: mapping), [0: .name])
    }

    func testAListWithARequiredPhotoFieldCantImport() {
        var schema = SchemaDraft()
        let optional = schema.addField(type: .photo)
        XCTAssertNil(SpreadsheetImport.blockingPhotoField(in: schema))

        update(&schema, optional) { $0.isRequired = true }

        XCTAssertEqual(SpreadsheetImport.blockingPhotoField(in: schema)?.id, optional)
    }

    func testAFileIsRefusedWholeWhenItHasMoreEntriesThanTheRoomLeft() throws {
        let file = try SpreadsheetImport(csv: "Name\nA\nB\nC\n")
        let preview = file.preview(schema: SchemaDraft(), mapping: [0: .name], locale: uk)

        XCTAssertFalse(preview.exceeds(room: 3))
        XCTAssertTrue(preview.exceeds(room: 2))
    }

    func testAnExportReadsBackAsTheSameEntries() throws {
        var schema = SchemaDraft(placesEnabled: true)
        let notes = schema.addField(type: .text)
        update(&schema, notes) { $0.name = "Notes" }
        let entry = Entry(
            id: EntryID(), name: "=Padella, \"Borough\"", rating: 8.5,
            place: Place(latitude: 51.505, longitude: -0.09, name: "Padella"), isFavorite: true,
            addedAt: Date(), fieldValues: [notes: .text("-ish\nreally")]
        )
        let csv = SpreadsheetExport(schema: schema, entries: [entry], calendar: CalendarDay.utc).csv()

        let file = try SpreadsheetImport(csv: csv)
        let draft = file.preview(schema: schema, mapping: file.suggestedMapping(for: schema), locale: uk).drafts[0]

        XCTAssertEqual(draft.name, entry.name)
        XCTAssertEqual(draft.rating, entry.rating)
        XCTAssertEqual(draft.place, entry.place)
        XCTAssertTrue(draft.isFavorite)
        XCTAssertEqual(draft.fieldValue(for: notes)?.value, .text("-ish\nreally"))
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        CalendarDay.utc.date(from: DateComponents(year: year, month: month, day: day))!
    }

    // MARK: Fixtures

    private struct RestaurantIDs {
        let cuisine: FieldDraft.ID
        let price: FieldDraft.ID
    }

    /// Rating and Places on, a Text Field "Cuisine" and a Number Field "Price" bounded 1–4.
    private func restaurants() -> (SchemaDraft, RestaurantIDs) {
        var schema = SchemaDraft(ratingEnabled: true, placesEnabled: true)
        let cuisine = schema.addField(type: .text)
        let price = schema.addField(type: .number)
        update(&schema, cuisine) { $0.name = "Cuisine" }
        update(&schema, price) {
            $0.name = "Price"
            $0.lowerBound = 1
            $0.upperBound = 4
        }
        return (schema, RestaurantIDs(cuisine: cuisine, price: price))
    }

    private func update(_ schema: inout SchemaDraft, _ id: FieldDraft.ID, _ change: (inout FieldDraft) -> Void) {
        var field = schema.field(id)!
        change(&field)
        schema.updateField(field)
    }
}
