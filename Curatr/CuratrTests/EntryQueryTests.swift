import CoreLocation
import XCTest
@testable import Curatr

final class EntryQueryTests: XCTestCase {
    func testWithNothingAppliedEntriesKeepTheirNewestFirstOrder() {
        let entries = [entry("Padella"), entry("Bao"), entry("Dishoom")]

        let shown = EntryQuery().apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Padella", "Bao", "Dishoom"])
    }

    func testSearchMatchesNamesIgnoringCaseAndAccents() {
        let entries = [entry("Café Murano"), entry("Bao"), entry("Le Café Anglais")]

        let shown = EntryQuery(search: "  cafe ").apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Café Murano", "Le Café Anglais"])
    }

    func testSearchLooksAtTheNameOnlyNeverAFieldValue() {
        var schema = SchemaDraft()
        let notesID = schema.addField(type: .text)
        let entries = [entry("Bao", [notesID: .text("Great cafe nearby")])]

        let shown = EntryQuery(search: "cafe").apply(to: entries, schema: schema)

        XCTAssertEqual(shown, [])
    }

    func testSearchAlsoMatchesThePlaceNameWhenTheListUsesPlaces() {
        let schema = SchemaDraft(placesEnabled: true)
        let entries = [
            entry("Pasta night", place: Place(latitude: 51.5, longitude: -0.09, name: "Padella Borough", address: nil)),
            entry("Bao"),
            entry("Padella", place: Place(latitude: 51.5, longitude: -0.12, name: "Padella Shoreditch", address: nil)),
        ]

        let shown = EntryQuery(search: "pádella").apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Pasta night", "Padella"])
    }

    func testSearchNeverMatchesAPlacesAddress() {
        let schema = SchemaDraft(placesEnabled: true)
        let entries = [
            entry("Padella", place: Place(latitude: 51.5, longitude: -0.09, name: "Padella", address: "6 Southwark St")),
            entry("Viewpoint", place: Place(latitude: 51.5, longitude: -0.09, name: nil, address: "Southwark Bridge")),
        ]

        let shown = EntryQuery(search: "southwark").apply(to: entries, schema: schema)

        XCTAssertEqual(shown, [])
    }

    func testSearchIgnoresPlaceNamesWhileTheListHasPlacesOff() {
        let entries = [entry("Pasta night", place: Place(latitude: 51.5, longitude: -0.09, name: "Padella", address: nil))]

        let shown = EntryQuery(search: "padella").apply(to: entries, schema: SchemaDraft(placesEnabled: false))

        XCTAssertEqual(shown, [])
    }

    func testTheSearchPromptNamesWhatSearchMatches() {
        XCTAssertEqual(EntryQuery.searchPrompt(for: SchemaDraft()), "Search by Name")
        XCTAssertEqual(EntryQuery.searchPrompt(for: SchemaDraft(placesEnabled: true)), "Search by Name or Place")
    }

    func testSortingByNameIsAlphabeticalIgnoringCase() {
        let entries = [entry("dishoom"), entry("Bao"), entry("Éclair Bar"), entry("Padella")]

        let ascending = EntryQuery(sorts: [EntrySort(key: .name, ascending: true)]).apply(to: entries, schema: SchemaDraft())
        let descending = EntryQuery(sorts: [EntrySort(key: .name, ascending: false)]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(ascending.map(\.name), ["Bao", "dishoom", "Éclair Bar", "Padella"])
        XCTAssertEqual(descending.map(\.name), ["Padella", "Éclair Bar", "dishoom", "Bao"])
    }

    func testUnratedEntriesSortLastWhicheverWayRatingIsSorted() {
        let entries = [entry("Unrated"), entry("Seven", rating: 7), entry("Zero", rating: 0), entry("Nine", rating: 9.5)]

        let highestFirst = EntryQuery(sorts: [EntrySort(key: .rating, ascending: false)]).apply(to: entries, schema: SchemaDraft())
        let lowestFirst = EntryQuery(sorts: [EntrySort(key: .rating, ascending: true)]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(highestFirst.map(\.name), ["Nine", "Seven", "Zero", "Unrated"])
        XCTAssertEqual(lowestFirst.map(\.name), ["Zero", "Seven", "Nine", "Unrated"])
    }

    func testEntriesThatTieKeepTheirNewestFirstOrder() {
        let entries = [entry("Newer", rating: 8), entry("Unrated newer"), entry("Older", rating: 8), entry("Unrated older")]

        let shown = EntryQuery(sorts: [EntrySort(key: .rating, ascending: false)]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Newer", "Older", "Unrated newer", "Unrated older"])
    }

    func testALowerSortFactorOrdersEntriesThatTieOnTheOnesAboveIt() {
        var schema = SchemaDraft()
        let cuisineID = schema.addField(type: .text)
        let entries = [
            entry("Padella", rating: 9, [cuisineID: .text("Italian")]),
            entry("Bao", rating: 8, [cuisineID: .text("Taiwanese")]),
            entry("Bancone", rating: 7, [cuisineID: .text("Italian")]),
            entry("Xi'an Impression", rating: 9, [cuisineID: .text("Chinese")]),
            entry("Unknown cuisine", rating: 10),
        ]
        let query = EntryQuery(sorts: [
            EntrySort(key: .field(cuisineID), ascending: true),
            EntrySort(key: .rating, ascending: false),
        ])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Xi'an Impression", "Padella", "Bancone", "Bao", "Unknown cuisine"])
    }

    func testReorderingSortFactorsChangesWhichOneLeads() {
        var schema = SchemaDraft()
        let cuisineID = schema.addField(type: .text)
        let entries = [
            entry("Padella", rating: 9, [cuisineID: .text("Italian")]),
            entry("Bao", rating: 8, [cuisineID: .text("Taiwanese")]),
            entry("Bancone", rating: 7, [cuisineID: .text("Italian")]),
        ]
        let query = EntryQuery(sorts: [
            EntrySort(key: .rating, ascending: true),
            EntrySort(key: .field(cuisineID), ascending: true),
        ])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Bancone", "Bao", "Padella"])
    }

    func testAMissingValueOnALowerFactorStillSortsLastAmongItsTies() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        let entries = [
            entry("No price", rating: 8),
            entry("Dear", rating: 8, [priceID: .number(30)]),
            entry("Cheap", rating: 8, [priceID: .number(10)]),
        ]
        let query = EntryQuery(sorts: [
            EntrySort(key: .rating, ascending: false),
            EntrySort(key: .field(priceID), ascending: false),
        ])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Dear", "Cheap", "No price"])
    }

    func testASortFactorThatNoLongerAppliesIsSkippedWhileTheOthersStillSort() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(false)
        let entries = [entry("Padella", rating: 2), entry("Bao", rating: 9)]
        let query = EntryQuery(sorts: [
            EntrySort(key: .rating, ascending: false),
            EntrySort(key: .field(FieldDraft.ID()), ascending: true),
            EntrySort(key: .name, ascending: true),
        ])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Bao", "Padella"])
    }

    func testSortingByDateAddedCanShowOldestFirst() {
        let entries = [entry("Newest"), entry("Middle"), entry("Oldest")]

        let oldestFirst = EntryQuery(sorts: [EntrySort(key: .dateAdded, ascending: true)]).apply(to: entries, schema: SchemaDraft())
        let newestFirst = EntryQuery(sorts: [EntrySort(key: .dateAdded, ascending: false)]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(oldestFirst.map(\.name), ["Oldest", "Middle", "Newest"])
        XCTAssertEqual(newestFirst.map(\.name), ["Newest", "Middle", "Oldest"])
    }

    func testDateAddedCanSettleTiesOldestFirstBelowAnotherFactor() {
        let entries = [entry("Newer eight", rating: 8), entry("Nine", rating: 9), entry("Older eight", rating: 8)]
        let query = EntryQuery(sorts: [EntrySort(key: .rating, ascending: false), EntrySort(key: .dateAdded, ascending: true)])

        let shown = query.apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Nine", "Older eight", "Newer eight"])
    }

    func testEveryListCanBeSortedByDateAdded() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(false)

        XCTAssertEqual(EntrySortKey.available(in: schema), [.dateAdded, .name])
    }

    func testSortingByANumberFieldIsNumericWithMissingValuesLast() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        let entries = [entry("No price"), entry("Twelve", [priceID: .number(12)]), entry("Nine", [priceID: .number(9)])]

        let shown = EntryQuery(sorts: [EntrySort(key: .field(priceID), ascending: true)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Nine", "Twelve", "No price"])
    }

    func testSortingByADateFieldIsChronological() {
        var schema = SchemaDraft()
        let visitedID = schema.addField(type: .date)
        let entries = [
            entry("March", [visitedID: .date(date("2026-03-01"))]),
            entry("Never"),
            entry("July", [visitedID: .date(date("2026-07-01"))]),
            entry("January", [visitedID: .date(date("2026-01-01"))]),
        ]

        let shown = EntryQuery(sorts: [EntrySort(key: .field(visitedID), ascending: false)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["July", "March", "January", "Never"])
    }

    func testSortingByATextFieldIsAlphabetical() {
        var schema = SchemaDraft()
        let cuisineID = schema.addField(type: .text)
        let entries = [
            entry("Padella", [cuisineID: .text("italian")]),
            entry("Bao", [cuisineID: .text("Taiwanese")]),
            entry("Dishoom", [cuisineID: .text("Indian")]),
        ]

        let shown = EntryQuery(sorts: [EntrySort(key: .field(cuisineID), ascending: true)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Dishoom", "Padella", "Bao"])
    }

    func testSortingByABooleanFieldPutsNoBeforeYes() {
        var schema = SchemaDraft()
        let revisitID = schema.addField(type: .boolean)
        let entries = [
            entry("Yes", [revisitID: .boolean(true)]),
            entry("Unanswered"),
            entry("No", [revisitID: .boolean(false)]),
        ]

        let shown = EntryQuery(sorts: [EntrySort(key: .field(revisitID), ascending: true)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["No", "Yes", "Unanswered"])
    }

    func testSortingByASingleSelectFieldFollowsTheOptionsOwnOrderNotTheAlphabet() {
        let cheap = FieldOptionDraft(name: "Cheap")
        let mid = FieldOptionDraft(name: "Mid")
        let expensive = FieldOptionDraft(name: "Expensive")
        let (schema, priceBandID) = schemaWithSelect(.singleSelect, options: [cheap, mid, expensive])
        let entries = [
            entry("Expensive", [priceBandID: .singleSelect(expensive.id)]),
            entry("Cheap", [priceBandID: .singleSelect(cheap.id)]),
            entry("Mid", [priceBandID: .singleSelect(mid.id)]),
        ]

        let shown = EntryQuery(sorts: [EntrySort(key: .field(priceBandID), ascending: true)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Cheap", "Mid", "Expensive"])
    }

    func testASortThatNoLongerAppliesToTheListFallsBackToNewestFirst() {
        let option = FieldOptionDraft(name: "Spicy")
        var (schema, tagsID) = schemaWithSelect(.multiSelect, options: [option])
        let photosID = schema.addField(type: .photo)
        schema.setRatingEnabled(false)
        let entries = [entry("Newer", rating: 2, [tagsID: .multiSelect([option.id])]), entry("Older", rating: 9)]

        for key in [EntrySortKey.field(tagsID), .field(photosID), .field(FieldDraft.ID()), .rating] {
            let shown = EntryQuery(sorts: [EntrySort(key: key, ascending: false)]).apply(to: entries, schema: schema)
            XCTAssertEqual(shown.map(\.name), ["Newer", "Older"], "\(key)")
        }
    }

    func testARatingRangeKeepsRatingsInsideItInclusiveAndDropsUnratedEntries() {
        let entries = [entry("Six", rating: 6), entry("Seven", rating: 7), entry("Unrated"), entry("Nine", rating: 9), entry("Ten", rating: 10)]

        let shown = EntryQuery(filters: [.ratingRange(min: 7, max: 9)]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Seven", "Nine"])
    }

    func testANumberRangeMayBeOpenAtEitherEnd() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        let entries = [entry("Five", [priceID: .number(5)]), entry("Twenty", [priceID: .number(20)]), entry("No price")]

        let atLeastTen = EntryQuery(filters: [.numberRange(priceID, min: 10, max: nil)]).apply(to: entries, schema: schema)
        let atMostTen = EntryQuery(filters: [.numberRange(priceID, min: nil, max: 10)]).apply(to: entries, schema: schema)

        XCTAssertEqual(atLeastTen.map(\.name), ["Twenty"])
        XCTAssertEqual(atMostTen.map(\.name), ["Five"])
    }

    func testADateRangeIncludesBothEnds() {
        var schema = SchemaDraft()
        let visitedID = schema.addField(type: .date)
        let entries = [
            entry("January", [visitedID: .date(date("2026-01-01"))]),
            entry("March", [visitedID: .date(date("2026-03-01"))]),
            entry("July", [visitedID: .date(date("2026-07-01"))]),
            entry("Never"),
        ]

        let shown = EntryQuery(filters: [.dateRange(visitedID, from: date("2026-03-01"), through: date("2026-07-01"))])
            .apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["March", "July"])
    }

    func testABooleanFilterKeepsOnlyEntriesWithThatAnswer() {
        var schema = SchemaDraft()
        let revisitID = schema.addField(type: .boolean)
        let entries = [entry("Yes", [revisitID: .boolean(true)]), entry("No", [revisitID: .boolean(false)]), entry("Unanswered")]

        let shown = EntryQuery(filters: [.boolean(revisitID, false)]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["No"])
    }

    func testAnOptionFilterOnASingleSelectKeepsEntriesHoldingAnyPickedOption() {
        let cheap = FieldOptionDraft(name: "Cheap")
        let mid = FieldOptionDraft(name: "Mid")
        let expensive = FieldOptionDraft(name: "Expensive")
        let (schema, priceBandID) = schemaWithSelect(.singleSelect, options: [cheap, mid, expensive])
        let entries = [
            entry("Cheap", [priceBandID: .singleSelect(cheap.id)]),
            entry("Mid", [priceBandID: .singleSelect(mid.id)]),
            entry("Expensive", [priceBandID: .singleSelect(expensive.id)]),
            entry("Unbanded"),
        ]

        let shown = EntryQuery(filters: [.options(priceBandID, [cheap.id, expensive.id])]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Cheap", "Expensive"])
    }

    func testAnOptionFilterOnAMultiSelectKeepsEntriesHoldingAnyPickedOption() {
        let spicy = FieldOptionDraft(name: "Spicy")
        let vegan = FieldOptionDraft(name: "Vegan")
        let late = FieldOptionDraft(name: "Open late")
        let (schema, tagsID) = schemaWithSelect(.multiSelect, options: [spicy, vegan, late])
        let entries = [
            entry("Spicy and late", [tagsID: .multiSelect([spicy.id, late.id])]),
            entry("Vegan", [tagsID: .multiSelect([vegan.id])]),
            entry("Late", [tagsID: .multiSelect([late.id])]),
            entry("Untagged"),
        ]

        let shown = EntryQuery(filters: [.options(tagsID, [spicy.id, vegan.id])]).apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Spicy and late", "Vegan"])
    }

    func testFiltersSearchAndSortCombineAndEveryConditionMustHold() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        let revisitID = schema.addField(type: .boolean)
        let entries = [
            entry("Bao Borough", rating: 7, [priceID: .number(15), revisitID: .boolean(true)]),
            entry("Bao Soho", rating: 9, [priceID: .number(18), revisitID: .boolean(true)]),
            entry("Bao Fitzrovia", rating: 8, [priceID: .number(40), revisitID: .boolean(true)]),
            entry("Bao King's Cross", rating: 9.5, [priceID: .number(16), revisitID: .boolean(false)]),
            entry("Padella", rating: 10, [priceID: .number(12), revisitID: .boolean(true)]),
        ]
        let query = EntryQuery(
            search: "bao",
            sorts: [EntrySort(key: .rating, ascending: false)],
            filters: [.numberRange(priceID, min: nil, max: 20), .boolean(revisitID, true)]
        )

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Bao Soho", "Bao Borough"])
    }

    func testAFilterThatNoLongerAppliesToTheListIsIgnored() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(false)
        let entries = [entry("Rated", rating: 9), entry("Unrated")]

        let shown = EntryQuery(filters: [.ratingRange(min: 8, max: nil), .numberRange(FieldDraft.ID(), min: 1, max: nil)])
            .apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Rated", "Unrated"])
    }

    func testAFilterAddedButNotYetSetNarrowsNothing() {
        var schema = SchemaDraft()
        let priceID = schema.addField(type: .number)
        let visitedID = schema.addField(type: .date)
        let tagsID = schema.addField(type: .multiSelect)
        let entries = [entry("Priced", rating: 8, [priceID: .number(12)]), entry("Bare")]
        let query = EntryQuery(filters: [
            .ratingRange(min: nil, max: nil),
            .numberRange(priceID, min: nil, max: nil),
            .dateRange(visitedID, from: nil, through: nil),
            .options(tagsID, []),
        ])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Priced", "Bare"])
        XCTAssertTrue(query.filters.allSatisfy { !$0.applies(to: schema) })
    }

    func testTheFilterOffersARetiredOptionOnlyWhileAnEntryStillHoldsIt() {
        let italian = FieldOptionDraft(name: "Italian")
        let held = FieldOptionDraft(name: "Fusion", retired: true, inUse: true)
        let unused = FieldOptionDraft(name: "Discontinued", retired: true, inUse: true)
        let thai = FieldOptionDraft(name: "Thai")
        let (schema, cuisineID) = schemaWithSelect(.singleSelect, options: [italian, held, unused, thai])
        let entries = [entry("Padella", [cuisineID: .singleSelect(italian.id)]), entry("Fusion place", [cuisineID: .singleSelect(held.id)])]

        let offered = EntryFilter.offeredOptions(for: schema.fields[0], in: entries)

        XCTAssertEqual(offered.map(\.name), ["Italian", "Fusion", "Thai"])
    }

    func testTheFilterOffersARetiredOptionHeldInsideAMultiSelect() {
        let spicy = FieldOptionDraft(name: "Spicy", retired: true)
        let vegan = FieldOptionDraft(name: "Vegan")
        let (schema, tagsID) = schemaWithSelect(.multiSelect, options: [spicy, vegan])
        let entries = [entry("Dishoom", [tagsID: .multiSelect([vegan.id, spicy.id])])]

        let offered = EntryFilter.offeredOptions(for: schema.fields[0], in: entries)

        XCTAssertEqual(offered.map(\.name), ["Spicy", "Vegan"])
    }

    private func schemaWithSelect(_ type: FieldType, options: [FieldOptionDraft]) -> (SchemaDraft, FieldDraft.ID) {
        var schema = SchemaDraft()
        let fieldID = schema.addField(type: type)
        var field = schema.fields[0]
        field.options = options
        schema.updateField(field)
        return (schema, fieldID)
    }

    private func date(_ iso: String) -> Date {
        try! Date(iso + "T12:00:00Z", strategy: .iso8601)
    }

    // MARK: Distance (#156)

    /// The phone standing at Borough Market.
    private let borough = CLLocationCoordinate2D(latitude: 51.5055, longitude: -0.0910)

    private func spot(_ latitude: Double, _ longitude: Double) -> Place {
        Place(latitude: latitude, longitude: longitude, name: nil, address: nil)
    }

    func testDistanceIsOfferedOnlyWhileTheListUsesPlaces() {
        XCTAssertFalse(EntrySortKey.available(in: SchemaDraft()).contains(.distance))
        XCTAssertTrue(EntrySortKey.available(in: SchemaDraft(placesEnabled: true)).contains(.distance))
    }

    func testSortingByDistanceOrdersNearestFirstWithEntriesWithoutAPlaceLast() {
        let entries = [
            entry("No Place"),
            entry("Shoreditch", place: spot(51.5246, -0.0786)),
            entry("Padella", place: spot(51.5054, -0.0907)),
            entry("Brixton", place: spot(51.4613, -0.1156)),
        ]
        let query = EntryQuery(sorts: [EntrySort(key: .distance, ascending: true)])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: true), phoneAt: borough)

        XCTAssertEqual(shown.map(\.name), ["Padella", "Shoreditch", "Brixton", "No Place"])
    }

    func testSortingByDistanceFarthestFirstStillPutsEntriesWithoutAPlaceLast() {
        let entries = [
            entry("No Place"),
            entry("Padella", place: spot(51.5054, -0.0907)),
            entry("Brixton", place: spot(51.4613, -0.1156)),
        ]
        let query = EntryQuery(sorts: [EntrySort(key: .distance, ascending: false)])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: true), phoneAt: borough)

        XCTAssertEqual(shown.map(\.name), ["Brixton", "Padella", "No Place"])
    }

    func testWithoutTheirLocationDistanceIsSkippedAndTheOtherFactorsStillSort() {
        let entries = [
            entry("Brixton", rating: 9, place: spot(51.4613, -0.1156)),
            entry("Padella", rating: 7, place: spot(51.5054, -0.0907)),
            entry("Unrated"),
        ]
        let query = EntryQuery(sorts: [
            EntrySort(key: .distance, ascending: true),
            EntrySort(key: .rating, ascending: true),
        ])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: true), phoneAt: nil)

        XCTAssertEqual(shown.map(\.name), ["Padella", "Brixton", "Unrated"])
    }

    func testDistanceDoesNothingWhileTheListHasPlacesOff() {
        let entries = [
            entry("Brixton", place: spot(51.4613, -0.1156)),
            entry("Padella", place: spot(51.5054, -0.0907)),
        ]
        let query = EntryQuery(sorts: [EntrySort(key: .distance, ascending: true)])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: false), phoneAt: borough)

        XCTAssertEqual(shown.map(\.name), ["Brixton", "Padella"])
    }

    func testEntriesTheSameDistanceAwayKeepTheirNewestFirstOrder() {
        let entries = [
            entry("Newer", place: spot(51.5054, -0.0907)),
            entry("Older", place: spot(51.5054, -0.0907)),
        ]
        let query = EntryQuery(sorts: [EntrySort(key: .distance, ascending: true)])

        let shown = query.apply(to: entries, schema: SchemaDraft(placesEnabled: true), phoneAt: borough)

        XCTAssertEqual(shown.map(\.name), ["Newer", "Older"])
    }

    // MARK: Favorites only (#192)

    func testFavoritesOnlyKeepsJustTheFavoritesAsSoonAsItIsAdded() {
        let entries = [entry("Padella", rating: 9.8), entry("Bao", rating: 6, favorite: true), entry("Unrated", favorite: true)]

        let shown = EntryQuery(filters: [.favoritesOnly]).apply(to: entries, schema: SchemaDraft())

        XCTAssertEqual(shown.map(\.name), ["Bao", "Unrated"])
    }

    func testFavoritesOnlyCombinesWithSearchOtherFiltersAndTheArea() {
        let schema = SchemaDraft(ratingEnabled: true, placesEnabled: true)
        let london = MapArea(south: 51.40, north: 51.60, west: -0.30, east: 0.10)
        let soho = Place(latitude: 51.513, longitude: -0.135, name: nil, address: nil)
        let paris = Place(latitude: 48.86, longitude: 2.35, name: nil, address: nil)
        let entries = [
            entry("Bao Soho", rating: 8, place: soho, favorite: true),
            entry("Bao Paris", rating: 9, place: paris, favorite: true),
            entry("Bao Fitzrovia", rating: 9, place: soho),
            entry("Bao Borough", rating: 6, place: soho, favorite: true),
            entry("Padella", rating: 10, place: soho, favorite: true),
        ]
        let query = EntryQuery(search: "bao", filters: [.favoritesOnly, .ratingRange(min: 7, max: nil), .area(london)])

        let shown = query.apply(to: entries, schema: schema)

        XCTAssertEqual(shown.map(\.name), ["Bao Soho"])
    }

    func testFavoritesOnlyAppliesToEveryListWhateverItsSchema() {
        var schema = SchemaDraft()
        schema.setRatingEnabled(false)

        XCTAssertTrue(EntryFilter.favoritesOnly.applies(to: schema))
        XCTAssertTrue(EntryFilter.favoritesOnly.applies(to: SchemaDraft(placesEnabled: true)))
        XCTAssertEqual(EntryFilter.favoritesOnly.subject, .favorite)
    }

    func testFavoritesOnlyLeavesTheOrderAlone() {
        let entries = [entry("Newer", rating: 6, favorite: true), entry("Older", rating: 9, favorite: true)]

        let shown = EntryQuery(filters: [.favoritesOnly]).apply(to: entries, schema: SchemaDraft(ratingEnabled: true))

        XCTAssertEqual(shown.map(\.name), ["Newer", "Older"])
    }

    func testFavoritesOnlyRoundTripsThroughItsEncoding() throws {
        let query = EntryQuery(search: "bao", filters: [.ratingRange(min: 7, max: nil), .favoritesOnly])

        let decoded = try JSONDecoder().decode(EntryQuery.self, from: JSONEncoder().encode(query))

        XCTAssertEqual(decoded, query)
    }

    func testAQueryRememberedBeforeFavoritesStillDecodes() throws {
        let remembered = """
        {"search": "bao", "sorts": [{"key": {"name": {}}, "ascending": true}], "filters": [{"ratingRange": {"min": 7}}]}
        """

        let decoded = try JSONDecoder().decode(EntryQuery.self, from: Data(remembered.utf8))

        XCTAssertEqual(
            decoded,
            EntryQuery(search: "bao", sorts: [EntrySort(key: .name, ascending: true)], filters: [.ratingRange(min: 7, max: nil)])
        )
    }

    private func entry(
        _ name: String, rating: Double? = nil, place: Place? = nil, favorite: Bool = false,
        _ fieldValues: [FieldDraft.ID: FieldValue] = [:]
    ) -> Entry {
        Entry(id: EntryID(), name: name, rating: rating, place: place, isFavorite: favorite, fieldValues: fieldValues)
    }
}
