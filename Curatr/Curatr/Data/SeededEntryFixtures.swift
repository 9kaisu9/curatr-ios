import Foundation

/// The `REAL_BACKEND` build configuration's stand-in for a real List browser's "Add Entry" entry
/// point — the same role `AddEntryFixtures` plays for the fake-repository build, but with fixed
/// ids matching `supabase/seed.sql` instead of ones minted fresh each launch, since a real
/// `SupabaseEntryRepository` save needs `listID`/Field ids that actually exist in Postgres.
///
/// Manual verification caveat: `supabase/seed.sql`'s List is owned by a fixed seeded Account
/// (`11111111-1111-1111-1111-111111111111`), not whichever real Apple ID signs in on-device. RLS
/// only lets that List's actual owner write to it, so trying this against a real Sign in with
/// Apple session needs `list.account_id` updated to match the signed-in Account's real id first —
/// `select id from auth.users;` after signing in once, then `update list set account_id = '<id>'
/// where id = '33333333-3333-3333-3333-333333333333';` against the local Postgres instance.
enum SeededEntryFixtures {
    static let listID = ListID(rawValue: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)

    static let schema = SchemaDraft(
        fields: [
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000001")!,
                name: "Cuisine",
                type: .singleSelect,
                options: [
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000000a1")!, name: "Italian", inUse: true),
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000000a2")!, name: "Thai", inUse: true),
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000000a3")!, name: "Discontinued", retired: true, inUse: true),
                ],
                position: 0
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000002")!,
                name: "Price Level",
                type: .number,
                lowerBound: 1,
                upperBound: 4,
                position: 1
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000003")!,
                name: "Visited On",
                type: .date,
                position: 2
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000004")!,
                name: "Would Return",
                type: .boolean,
                position: 3
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000005")!,
                name: "Dietary Tags",
                type: .multiSelect,
                isRequired: true,
                options: [
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000005a1")!, name: "Vegetarian", inUse: true),
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000005a2")!, name: "Vegan"),
                    FieldOptionDraft(id: UUID(uuidString: "a0000000-0000-0000-0000-0000000005a3")!, name: "Gluten-Free"),
                ],
                position: 4
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000006")!,
                name: "Notes",
                type: .text,
                position: 5
            ),
            FieldDraft(
                id: UUID(uuidString: "a0000000-0000-0000-0000-000000000007")!,
                name: "Menu Photos",
                type: .photo,
                position: 6
            ),
        ],
        ratingEnabled: true,
        ratingRequired: true
    )
}
