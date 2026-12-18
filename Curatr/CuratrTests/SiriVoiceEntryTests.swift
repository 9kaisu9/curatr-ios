import XCTest
@testable import Curatr

/// A Voice Entry started from Siri (#234), as far as it goes without Siri: what each thing said
/// leaves the Entry holding, and what Siri does next.
final class SiriVoiceEntryTests: XCTestCase {
    private let cuisine = FieldDraft(name: "Cuisine", type: .text, isRequired: true, position: 0)
    private let notes = FieldDraft(name: "Notes", type: .text, position: 1)
    private lazy var schema = SchemaDraft(fields: [cuisine, notes], ratingRequired: true)
    private let list = ListSummary(id: ListID(), details: ListDetails(name: "Restaurants", writingStyle: .writtenUp))

    private func proposal(name: String? = nil, rating: Double? = nil, cuisine: String? = nil, favorite: Bool = false) -> EntryDraft {
        var draft = EntryDraft(schema: schema)
        if let name { draft.setProposedName(name) }
        if let rating { draft.setProposedRating(rating) }
        if let cuisine { draft.setProposedFieldValue(.text(cuisine), for: self.cuisine.id) }
        if favorite { draft.setProposedFavorite(true) }
        return draft
    }

    private func conversation(
        _ results: [Result<EntryDraft, Error>], schema: SchemaDraft? = nil, repository: FakeEntryRepository = FakeEntryRepository()
    ) -> (SiriVoiceEntry, FakeEntryExtractor) {
        let extractor = FakeEntryExtractor(results: results)
        return (SiriVoiceEntry(list: list, schema: schema ?? self.schema, extractor: extractor, entryRepository: repository), extractor)
    }

    // MARK: Filling it in

    func testACompleteEntryIsOfferedToSave() async throws {
        var (entry, _) = conversation([.success(proposal(name: "Padella", rating: 9, cuisine: "Italian"))])

        try await entry.hear("Padella, Italian, nine")

        XCTAssertEqual(entry.entry.name, "Padella")
        XCTAssertEqual(entry.nextStep, .choose([.save, .finishInCuratr, .cancel]))
    }

    func testMissingRequiredFieldsAreAskedForByName() async throws {
        var (entry, _) = conversation([.success(proposal(name: "Padella"))])

        try await entry.hear("Padella")

        XCTAssertEqual(entry.nextStep, .askFor(["Rating", "Cuisine"]))
    }

    func testAFollowUpAnswerAddsToWhatIsAlreadyFilled() async throws {
        var (entry, extractor) = conversation([
            .success(proposal(name: "Padella", favorite: true)),
            .success(proposal(rating: 9, cuisine: "Italian")),
        ])

        try await entry.hear("Padella, a favourite")
        try await entry.hear("Italian, nine")

        XCTAssertEqual(entry.entry.name, "Padella")
        XCTAssertEqual(entry.entry.rating, 9)
        XCTAssertEqual(entry.entry.fieldValue(for: cuisine.id)?.value, .text("Italian"))
        XCTAssertTrue(entry.entry.isFavorite)
        XCTAssertEqual(entry.nextStep, .choose([.save, .finishInCuratr, .cancel]))
        let filled = await extractor.receivedAlreadyFilled
        XCTAssertEqual(filled.map { $0?.name }, ["", "Padella"])
    }

    /// Every Voice Entry's transcript is kept server-side (CONTEXT.md), and the server never heard this one.
    func testEverythingSaidIsHandedOverToKeepEvenWhenExtractionFails() async throws {
        let outbox = VoiceEntryTranscriptOutbox(
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
        )
        let accountID = AccountID(rawValue: UUID())
        var entry = SiriVoiceEntry(
            list: list, schema: schema,
            extractor: FakeEntryExtractor(results: [.success(proposal(name: "Padella")), .failure(EntryExtractorError.extractionFailed)]),
            entryRepository: FakeEntryRepository(),
            keepTranscript: { try? await outbox.enqueue($0, for: accountID) }
        )

        try await entry.hear("Padella")
        try await entry.hear("Italian, nine")

        let kept = await outbox.queued()
        XCTAssertEqual(kept.map(\.transcript), ["Padella", "Italian, nine"])
    }

    // MARK: When Siri can't get it all

    func testAnAnswerThatLeavesTheSameGapIsNotAskedForTwice() async throws {
        var (entry, _) = conversation([
            .success(proposal(name: "Padella", rating: 9)), .success(proposal()),
        ])

        try await entry.hear("Padella, nine")
        XCTAssertEqual(entry.nextStep, .askFor(["Cuisine"]))
        try await entry.hear("er")

        XCTAssertEqual(entry.nextStep, .choose([.sayMore, .finishInCuratr, .cancel]))
        XCTAssertEqual(entry.missing, ["Cuisine"])
    }

    func testARequiredPhotoCanOnlyBeAddedInCuratr() async throws {
        let schema = SchemaDraft(fields: [FieldDraft(name: "Label", type: .photo, isRequired: true, position: 0)])
        var draft = EntryDraft(schema: schema)
        draft.setProposedName("Barolo")
        var (entry, _) = conversation([.success(draft)], schema: schema)

        try await entry.hear("Barolo")

        XCTAssertEqual(entry.nextStep, .choose([.finishInCuratr, .cancel]))
        XCTAssertEqual(entry.missing, ["Label"])
    }

    func testTheFirstThingSaidFailingEndsIt() async {
        var (entry, _) = conversation([.failure(EntryExtractorError.extractionFailed)])

        do {
            try await entry.hear("Padella")
            XCTFail("nothing was filled, so there's nothing to go on with")
        } catch {
            XCTAssertEqual(error as? EntryExtractorError, .extractionFailed)
        }
    }

    func testAFailedFollowUpKeepsWhatIsFilledAndSaysWhy() async throws {
        var (entry, _) = conversation([
            .success(proposal(name: "Padella", rating: 9)), .failure(EntryExtractorError.extractionFailed),
        ])

        try await entry.hear("Padella, nine")
        try await entry.hear("Italian")

        XCTAssertEqual(entry.entry.name, "Padella")
        XCTAssertEqual(entry.notice, "Couldn't process your Voice Entry. Check your connection and try again.")
        XCTAssertEqual(entry.nextStep, .choose([.sayMore, .finishInCuratr, .cancel]))
    }

    func testRunningOutOfVoiceEntriesMidwayLeavesFinishingInCuratr() async throws {
        var (entry, _) = conversation([
            .success(proposal(name: "Padella", rating: 9)), .failure(EntryExtractorError.quotaExhausted),
        ])

        try await entry.hear("Padella, nine")
        try await entry.hear("Italian")

        XCTAssertEqual(entry.nextStep, .choose([.finishInCuratr, .cancel]))
    }

    // MARK: Saving

    func testNothingIsWrittenUntilSave() async throws {
        let repository = FakeEntryRepository()
        var (entry, _) = conversation(
            [.success(proposal(name: "Padella", rating: 9, cuisine: "Italian", favorite: true))], repository: repository
        )

        try await entry.hear("Padella")
        let before = await repository.savedEntries
        XCTAssertTrue(before.isEmpty)
        let didSave = await entry.save()

        XCTAssertTrue(didSave)
        let saved = await repository.savedEntries
        XCTAssertEqual(saved.map(\.listID), [list.id])
        XCTAssertEqual(saved.first?.entry.name, "Padella")
        XCTAssertEqual(saved.first?.entry.isFavorite, true)
    }

    func testAFailedSaveSaysWhyAndOffersToTryAgain() async throws {
        let repository = FakeEntryRepository(saveError: EntryRepositoryError.entryCapReached)
        var (entry, _) = conversation([.success(proposal(name: "Padella", rating: 9, cuisine: "Italian"))], repository: repository)

        try await entry.hear("Padella")
        let didSave = await entry.save()

        XCTAssertFalse(didSave)
        XCTAssertEqual(entry.notice, "This List is full.")
        XCTAssertEqual(entry.nextStep, .choose([.save, .finishInCuratr, .cancel]))
    }

    func testAnEntryMissingARequiredValueIsNeverSaved() async throws {
        let repository = FakeEntryRepository()
        var (entry, _) = conversation([.success(proposal(name: "Padella"))], repository: repository)

        try await entry.hear("Padella")
        let didSave = await entry.save()

        XCTAssertFalse(didSave)
        let saved = await repository.savedEntries
        XCTAssertTrue(saved.isEmpty)
    }
}
