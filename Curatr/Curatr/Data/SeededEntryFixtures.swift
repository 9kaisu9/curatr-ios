import Foundation

/// The List `supabase/seed.sql` creates, with its fixed ids, for tests and manual checks that need a
/// List already in Postgres — a real `SupabaseEntryRepository` save needs `listID`/Field ids that
/// actually exist there.
///
/// Manual verification caveat: `supabase/seed.sql`'s List is owned by a fixed seeded Account
/// (`ownerAccountID`), not whichever real Apple ID signs in on-device. RLS only lets that List's
/// actual owner write to it, so the session has to *be* that Account. The DEBUG-only
/// `AuthSessionStore.signIn(email:password:)`, with `ownerEmail`/`ownerPassword` below, arrives
/// there without hand-editing `list.account_id`. A real password grant, so it works against a
/// deployed project too — which is what lets a device reach a real backend without the Sign in
/// with Apple entitlement (#75).
///
/// A real Sign in with Apple session, by contrast, gets a fresh Supabase-assigned id that won't
/// match, and still needs `list.account_id` repointed at it by hand.
enum SeededEntryFixtures {
    static let listID = ListID(rawValue: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
    static let ownerAccountID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    /// `supabase/seed.sql`'s second Account. The Debug build's fakes give it a public Profile, so a
    /// Profile as others see it can be reached on the Simulator.
    static let otherAccountID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    /// `supabase/test_accounts.sql`'s brand-new Account: no Lists, Trial Grant untouched — first run
    /// (#179). The Debug build's fakes start it empty too, rather than seeded like everyone else.
    static let newAccountID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!

    #if DEBUG
    /// Credentials `supabase/seed.sql` gives `ownerAccountID`. Not a secret in any meaningful
    /// sense — they only ever unlock seeded test data — but DEBUG-only so they can't ship.
    static let ownerEmail = "owner@example.com"
    static let ownerPassword = "curatr-local-dev"
    #endif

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
