import XCTest
@testable import Curatr

final class FakeSchemaRepositoryTests: XCTestCase {
    func testCreateRecordsTheListAndSchemaAndReturnsAnID() async throws {
        let repository = FakeSchemaRepository()
        var draft = SchemaDraft()
        draft.addField(type: .text)
        let list = NewList(name: "Restaurants")

        let listID = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists.count, 1)
        XCTAssertEqual(createdLists[0].list, list)
        XCTAssertEqual(createdLists[0].schema, draft)
        XCTAssertNotNil(listID)
    }

    func testCreatePassesTheListDescriptionThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants", description: "Places I've eaten")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.description, "Places I've eaten")
    }

    func testCreateDefaultsToPrivateVisibility() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .private)
    }

    func testCreatePassesTheListVisibilityThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants", visibility: .public)

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .public)
    }

    func testCreatePassesTheListIconThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants", icon: "fork.knife")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.icon, "fork.knife")
    }

    func testCreateDefaultsToNoIcon() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertNil(createdLists[0].list.icon)
    }

    func testSaveRecordsTheSchemaAndListID() async throws {
        let repository = FakeSchemaRepository()
        let listID = ListID()
        var draft = SchemaDraft()
        draft.addField(type: .text)

        try await repository.save(schema: draft, for: listID)

        let savedSchemas = await repository.savedSchemas
        XCTAssertEqual(savedSchemas.count, 1)
        XCTAssertEqual(savedSchemas[0].schema, draft)
        XCTAssertEqual(savedSchemas[0].listID, listID)
    }
}
