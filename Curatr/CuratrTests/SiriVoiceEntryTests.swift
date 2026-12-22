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
        _ results: [Result<EntryDraft, Error>], schema: SchemaDraft? = nil, repository: FakeEntryRepository = FakeEntryRepository(),
        allowance: VoiceEntryAllowanceStore = FakeEntitlement()
    ) -> (SiriVoiceEntry, FakeEntryExtractor) {
        let extractor = FakeEntryExtractor(results: results)
        return (SiriVoiceEntry(list: list, schema: schema ?? self.schema, extractor: extractor, entryRepository: repository, allowanceStore: allowance), extractor)
    }

    // MARK: Filling it in

    func testACompleteEntryIsOfferedToSave() async throws {
        var (entry, _) = conversation([.success(proposal(name: "Padella", rating: 9, cuisine: "Italian"))])

        try await entry.hear("Padella, Italian, nine")

        XCTAssertEqual(entry.entry.name, "Padella")
        XCTAssertEqual(entry.choices, [.save, .finishInCuratr, .cancel])
    }

    func testMissingRequiredFieldsAreAskedForByName() async throws {
        var (entry, _) = conversation([.success(proposal(name: "Padella"))])

        try await entry.hear("Padella")

        XCTAssertEqual(entry.missing, ["Rating", "Cuisine"])
        XCTAssertEqual(entry.choices, [.sayMore, .finishInCuratr, .cancel])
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
        XCTAssertEqual(entry.choices, [.save, .finishInCuratr, .cancel])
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
            allowanceStore: FakeEntitlement(),
            keepTranscript: { try? await outbox.enqueue($0, for: accountID) }
        )

        try await entry.hear("Padella")
        try await entry.hear("Italian, nine")

        let kept = await outbox.queued()
        XCTAssertEqual(kept.map(\.transcript), ["Padella", "Italian, nine"])
    }

    // MARK: When Siri can't get it all

    /// The app doesn't offer "Add more" with none left; asking here would take an answer only to refuse it.
    func testTheLastVoiceEntryIsNotFollowedByAnotherQuestion() async throws {
        var (entry, _) = conversation([.success(proposal(name: "Padella"))], allowance: FakeEntitlement(trialGrantRemaining: 0))

        try await entry.hear("Padella")

        XCTAssertEqual(entry.choices, [.finishInCuratr, .cancel])
        XCTAssertEqual(entry.notice.map { String(localized: $0) }, "You're out of Voice Entries for now. Try typing this one instead.")
    }

    func testTheLastVoiceEntrySaysNothingOfItWhenTheEntryIsComplete() async throws {
        var (entry, _) = conversation(
            [.success(proposal(name: "Padella", rating: 9, cuisine: "Italian"))], allowance: FakeEntitlement(trialGrantRemaining: 0)
        )

        try await entry.hear("Padella")

        XCTAssertNil(entry.notice)
        XCTAssertEqual(entry.choices, [.save, .finishInCuratr, .cancel])
    }

    func testARequiredPhotoCanOnlyBeAddedInCuratr() async throws {
        let schema = SchemaDraft(fields: [FieldDraft(name: "Label", type: .photo, isRequired: true, position: 0)])
        var draft = EntryDraft(schema: schema)
        draft.setProposedName("Barolo")
        var (entry, _) = conversation([.success(draft)], schema: schema)

        try await entry.hear("Barolo")

        XCTAssertEqual(entry.choices, [.finishInCuratr, .cancel])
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
        XCTAssertEqual(entry.notice.map { String(localized: $0) }, "Couldn't process your Voice Entry. Check your connection and try again.")
        XCTAssertEqual(entry.choices, [.sayMore, .finishInCuratr, .cancel])
    }

    func testRunningOutOfVoiceEntriesMidwayLeavesFinishingInCuratr() async throws {
        var (entry, _) = conversation([
            .success(proposal(name: "Padella", rating: 9)), .failure(EntryExtractorError.quotaExhausted),
        ])

        try await entry.hear("Padella, nine")
        try await entry.hear("Italian")

        XCTAssertEqual(entry.choices, [.finishInCuratr, .cancel])
    }

    // MARK: The List's Writing Style

    /// A Watched List arrives without its Writing Style, so it has to be asked for.
    func testAListSharedForEditingIsHeardInItsOwnWritingStyle() async throws {
        let shared = ListSummary(id: ListID(), details: ListDetails(name: "Restaurants"), access: .watching(.edit, invited: true))
        let extractor = FakeEntryExtractor(results: [.success(proposal(name: "Padella"))])
        let backend = SiriBackend(
            accountID: AccountID(rawValue: UUID()),
            schemaRepository: FakeSchemaRepository(
                schemasByListID: [shared.id: schema],
                listDetailsByListID: [shared.id: ListDetails(name: "Restaurants", writingStyle: .writtenUp)]
            ),
            sharingRepository: FakeSharingRepository(),
            entryRepository: FakeEntryRepository(),
            extractor: extractor,
            consentStore: FakeVoiceEntryConsentStore(),
            allowanceStore: FakeEntitlement()
        )

        var entry = try await backend.startEntry(on: shared)
        try await entry.hear("Padella")

        let styles = await extractor.receivedWritingStyles
        XCTAssertEqual(styles, [.writtenUp])
        XCTAssertEqual(entry.list.access, shared.access)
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
        XCTAssertEqual(entry.notice.map { String(localized: $0) }, "This List is full.")
        XCTAssertEqual(entry.choices, [.save, .finishInCuratr, .cancel])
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
