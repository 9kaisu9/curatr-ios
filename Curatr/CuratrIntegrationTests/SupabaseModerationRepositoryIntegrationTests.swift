import Foundation
import Supabase
import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset`. Exercise
/// via the `CuratrIntegrationTests` scheme, never `Curatr`'s.
///
/// `report_and_quarantine.test.sql` and `report_a_profile.test.sql` prove the rules; these prove the
/// Swift side of the round trip: a Report sent — on a List, or on the seeded owner's Profile
/// (`@oliveowner`) — and an email left on it, and what an owner is told — and refused — once an
/// operator has acted. The operator's actions run through the service-role client, standing in for
/// the SQL editor.
final class SupabaseModerationRepositoryIntegrationTests: XCTestCase {
    private var createdListIDs: [UUID] = []

    private let ownerSession = IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
    private let otherSession = IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)

    override func tearDown() async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("lift_quarantine", params: ["p_account_id": IntegrationTestSupport.ownerAccountID])
            .execute()
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("lift_profile_hold", params: ["p_account_id": IntegrationTestSupport.ownerAccountID])
            .execute()
        // As seed.sql left it, should a hold have cleared it.
        try await IntegrationTestSupport.serviceRoleClient
            .from("profile").update(["display_name": "Olive Owner"])
            .eq("account_id", value: IntegrationTestSupport.ownerAccountID)
            .execute()
        if !createdListIDs.isEmpty {
            // A Report has no foreign key on its List -- it outlives it -- so its rows go separately.
            try await IntegrationTestSupport.serviceRoleClient
                .from("report").delete().in("list_id", values: createdListIDs).execute()
            try await IntegrationTestSupport.serviceRoleClient
                .from("list").delete().in("id", values: createdListIDs).execute()
            createdListIDs = []
        }
        // A Profile's Reports name no List, so they go by the Account they're about.
        try await IntegrationTestSupport.serviceRoleClient
            .from("report").delete()
            .eq("subject_account_id", value: IntegrationTestSupport.ownerAccountID)
            .is("list_id", value: nil)
            .execute()
    }

    private func createList(_ details: ListDetails) async throws -> ListID {
        let listID = try await SupabaseSchemaRepository(accountSession: ownerSession).create(list: details, schema: SchemaDraft())
        createdListIDs.append(listID.rawValue)
        return listID
    }

    func testAReportIsSentByWhoeverCanSeeTheListAndTakesAnEmailOnce() async throws {
        let listID = try await createList(ListDetails(name: "Coffee"))
        let report = ReportDraft(category: .harassment, details: "Insults a named person.")

        do {
            _ = try await SupabaseModerationRepository(accountSession: otherSession).submitReport(report, about: .list(listID))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .notFound, "a Private List it holds no grant on is invisible to it")
        }

        let owner = SupabaseModerationRepository(accountSession: ownerSession)
        let reportID = try await owner.submitReport(report, about: .list(listID))

        do {
            try await owner.addEmail("not an address", to: reportID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .invalidEmail)
        }
        try await owner.addEmail("owner@example.com", to: reportID)
        do {
            try await owner.addEmail("someone@example.com", to: reportID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .notFound)
        }
    }

    /// An intimate image Report reaches `submit_intimate_image_report` with its declarations, and
    /// holds the Entry: its owner still loads it, marked held (#197).
    func testAnIntimateImageReportHoldsTheEntryAndItsOwnerSeesItHeld() async throws {
        let listID = try await createList(ListDetails(name: "Coffee", visibility: .public))
        let entries = SupabaseEntryRepository(accountSession: ownerSession)
        var entry = EntryDraft(schema: SchemaDraft())
        entry.setName("Padella")
        let entryID = try await entries.save(entry: entry, to: listID)
        var draft = IntimateImageReportDraft()
        draft.subjectRole = .subject
        draft.email = "not an address"
        draft.declared = true
        let moderation = SupabaseModerationRepository(accountSession: ownerSession)

        do {
            _ = try await moderation.submitIntimateImageReport(draft, about: entryID, in: listID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .invalidEmail)
        }
        draft.email = "me@example.com"
        _ = try await moderation.submitIntimateImageReport(draft, about: entryID, in: listID)

        let loaded = try await entries.load(listID: listID)
        XCTAssertEqual(loaded.first { $0.id == entryID }?.isHeld, true)
    }

    func testAProfileIsReportedByItsHandleAndTakesAnEmail() async throws {
        let other = SupabaseModerationRepository(accountSession: otherSession)
        let report = ReportDraft(category: .harassment, details: "The display name is a slur.")

        do {
            _ = try await other.submitReport(report, about: .profile(handle: "OliveOwner"))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .notFound, "a Profile that isn't public, as if nobody held it (#193)")
        }

        _ = try await createList(ListDetails(name: "Coffee", visibility: .public))
        let reportID = try await other.submitReport(report, about: .profile(handle: "OliveOwner"))
        try await other.addEmail("other@example.com", to: reportID)

        do {
            _ = try await other.submitReport(report, about: .profile(handle: "nobody_holds_this"))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .notFound, "a Handle no Account holds")
        }
    }

    func testAHeldListCarriesItsNoticeAndCantBeMadePublicAgain() async throws {
        let listID = try await createList(ListDetails(name: "Coffee", visibility: .public))
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("hold_list_private", params: ["p_list_id": listID.rawValue.uuidString, "p_category": "sexual_content"])
            .execute()

        let notices = try await SupabaseModerationRepository(accountSession: ownerSession).loadNotices()
        XCTAssertEqual(notices, ModerationNotices(quarantine: nil, heldLists: [listID: .sexualContent]))

        do {
            try await SupabaseSchemaRepository(accountSession: ownerSession)
                .saveListDetails(ListDetails(name: "Coffee", visibility: .public), for: listID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? SchemaRepositoryError, .listHeldPrivate)
        }
    }

    func testAHeldProfileIsClearedAndItsAccountIsToldWhyItCantEditIt() async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("hold_profile", params: [
                "p_account_id": IntegrationTestSupport.ownerAccountID.uuidString, "p_category": "harassment",
            ])
            .execute()

        let notices = try await SupabaseModerationRepository(accountSession: ownerSession).loadNotices()
        XCTAssertEqual(notices.ownProfileNotice, ModerationNotice.profileHeld(.harassment))

        let profiles = SupabaseProfileRepository(accountSession: ownerSession)
        let profile = try await profiles.loadOwnProfile().profile
        XCTAssertNil(profile.displayName)
        do {
            var edit = ProfileEdit(profile: profile)
            edit.displayName = "Olive Owner"
            _ = try await profiles.saveOwnProfile(edit)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .profileHeld)
        }
    }

    func testAQuarantinedAccountIsToldTheCategoryAndCantChangeItsLists() async throws {
        let listID = try await createList(ListDetails(name: "Coffee"))
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("quarantine_account", params: [
                "p_account_id": IntegrationTestSupport.ownerAccountID.uuidString, "p_category": "harassment",
            ])
            .execute()

        let notices = try await SupabaseModerationRepository(accountSession: ownerSession).loadNotices()
        XCTAssertEqual(notices.quarantine, .harassment)

        do {
            try await SupabaseSchemaRepository(accountSession: ownerSession)
                .saveListDetails(ListDetails(name: "Renamed"), for: listID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? SchemaRepositoryError, .accountQuarantined)
        }
    }
}
