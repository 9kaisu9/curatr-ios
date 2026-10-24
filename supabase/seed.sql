-- Local/test-only seed data: a fixed List/Schema for the Entry-writing path (#65) and the
-- Schema read path (#82) to test against, mirroring AddEntryFixtures.swift / SeededEntryFixtures.swift.

-- Two test accounts: the owning account, and a second account used to exercise RLS's
-- "a differently-owned write is rejected" behavior.
--
-- Both carry a password and an already-confirmed email so a password grant can land on these
-- exact ids. That is what lets a physical-device build reach this seeded List without Sign in
-- with Apple -- the entitlement Apple only grants paid Developer Program accounts (#75). The
-- password is a fixed local-dev credential, not a secret: it only ever guards seeded test data.
--
-- These two statements are written idempotently so they can be re-applied over a database that
-- was already seeded without them, rather than needing a full `supabase db reset`.
-- The empty-string token columns are not decoration: GoTrue scans them into non-nullable Go
-- strings, so leaving them NULL fails a password grant with a 500 "Database error querying
-- schema" rather than anything that points at the real cause.
insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    created_at, updated_at,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token
)
values
    (
        '00000000-0000-0000-0000-000000000000', '11111111-1111-1111-1111-111111111111',
        'authenticated', 'authenticated', 'owner@example.com',
        extensions.crypt('curatr-local-dev', extensions.gen_salt('bf')), now(), now(), now(),
        '', '', '', '', '', '', '', ''
    ),
    (
        '00000000-0000-0000-0000-000000000000', '22222222-2222-2222-2222-222222222222',
        'authenticated', 'authenticated', 'other@example.com',
        extensions.crypt('curatr-local-dev', extensions.gen_salt('bf')), now(), now(), now(),
        '', '', '', '', '', '', '', ''
    )
on conflict (id) do update set
    encrypted_password = excluded.encrypted_password,
    email_confirmed_at = excluded.email_confirmed_at,
    -- GoTrue scans this into a non-nullable time, and a row seeded before this statement
    -- existed won't have one, so the update branch has to fill it too.
    created_at = coalesce(auth.users.created_at, excluded.created_at),
    updated_at = now(),
    confirmation_token = excluded.confirmation_token,
    recovery_token = excluded.recovery_token,
    email_change = excluded.email_change,
    email_change_token_new = excluded.email_change_token_new,
    email_change_token_current = excluded.email_change_token_current,
    phone_change = excluded.phone_change,
    phone_change_token = excluded.phone_change_token,
    reauthentication_token = excluded.reauthentication_token;

-- GoTrue resolves a password grant through auth.identities, not auth.users alone, so each test
-- account needs its own email identity row or signing in fails with "Invalid login credentials".
insert into auth.identities (
    user_id, provider, provider_id, identity_data, last_sign_in_at, created_at, updated_at
)
values
    (
        '11111111-1111-1111-1111-111111111111', 'email', '11111111-1111-1111-1111-111111111111',
        jsonb_build_object(
            'sub', '11111111-1111-1111-1111-111111111111',
            'email', 'owner@example.com',
            'email_verified', true
        ),
        now(), now(), now()
    ),
    (
        '22222222-2222-2222-2222-222222222222', 'email', '22222222-2222-2222-2222-222222222222',
        jsonb_build_object(
            'sub', '22222222-2222-2222-2222-222222222222',
            'email', 'other@example.com',
            'email_verified', true
        ),
        now(), now(), now()
    )
on conflict (provider_id, provider) do nothing;

-- The seeded List, now with the identity and Schema columns #82 added. Kept in lockstep with
-- SeededEntryFixtures.swift: that fixture is what the REAL_BACKEND build and the integration tests
-- expect `load_schema` to hand back for this List, name-for-name and position-for-position.
insert into list (
    id, account_id, name, description, visibility, rating_enabled, rating_required
)
values (
    '33333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111',
    'Restaurants', 'Places worth going back to', 'private', true, true
);

-- Cuisine (Single-Select)
insert into field (id, list_id, type, name, position)
values ('a0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'single_select', 'Cuisine', 0);

insert into field_option (id, field_id, name, position, retired)
values
    ('a0000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-000000000001', 'Italian', 0, false),
    ('a0000000-0000-0000-0000-0000000000a2', 'a0000000-0000-0000-0000-000000000001', 'Thai', 1, false),
    ('a0000000-0000-0000-0000-0000000000a3', 'a0000000-0000-0000-0000-000000000001', 'Discontinued', 2, true);

-- Price Level (Number, bounds 1-4)
insert into field (id, list_id, type, name, position, lower_bound, upper_bound)
values ('a0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333', 'number', 'Price Level', 1, 1, 4);

-- Visited On (Date)
insert into field (id, list_id, type, name, position)
values ('a0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'date', 'Visited On', 2);

-- Would Return (Boolean)
insert into field (id, list_id, type, name, position)
values ('a0000000-0000-0000-0000-000000000004', '33333333-3333-3333-3333-333333333333', 'boolean', 'Would Return', 3);

-- Dietary Tags (Multi-Select, Required)
insert into field (id, list_id, type, name, position, is_required)
values ('a0000000-0000-0000-0000-000000000005', '33333333-3333-3333-3333-333333333333', 'multi_select', 'Dietary Tags', 4, true);

insert into field_option (id, field_id, name, position, retired)
values
    ('a0000000-0000-0000-0000-0000000005a1', 'a0000000-0000-0000-0000-000000000005', 'Vegetarian', 0, false),
    ('a0000000-0000-0000-0000-0000000005a2', 'a0000000-0000-0000-0000-000000000005', 'Vegan', 1, false),
    ('a0000000-0000-0000-0000-0000000005a3', 'a0000000-0000-0000-0000-000000000005', 'Gluten-Free', 2, false);

-- Notes (Text)
insert into field (id, list_id, type, name, position)
values ('a0000000-0000-0000-0000-000000000006', '33333333-3333-3333-3333-333333333333', 'text', 'Notes', 5);

-- Menu Photos (Photo) -- never a field_value row: its Photos live in `photo` (#86).
insert into field (id, list_id, type, name, position)
values ('a0000000-0000-0000-0000-000000000007', '33333333-3333-3333-3333-333333333333', 'photo', 'Menu Photos', 6);

-- The two Vault secrets `purge_photo_object()` (#86) needs to delete a Photo's bytes through the
-- Storage API. `kong:8000` is the local API gateway as the database container reaches it, not as
-- the host does (`127.0.0.1:54321`). The key is the local stack's fixed service-role key, the same
-- one `supabase start` prints and `IntegrationTestSupport` uses. A deployed project sets its own
-- pair once, by hand, never from this file.
select vault.create_secret('http://kong:8000', 'project_url')
where not exists (select 1 from vault.secrets where name = 'project_url');
select vault.create_secret(
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU',
    'service_role_key'
)
where not exists (select 1 from vault.secrets where name = 'service_role_key');

-- Both accounts' Profiles (#91), with a fixed @oliveowner and @ottoother rather than the random
-- Handle a first sign-in rolls, and names they've written for themselves.
insert into profile (account_id, handle, display_name, signed_in_name)
values
    ('11111111-1111-1111-1111-111111111111', 'oliveowner', 'Olive Owner', 'Olive Owner'),
    ('22222222-2222-2222-2222-222222222222', 'ottoother', 'Otto Other', 'Otto Other')
on conflict (account_id) do nothing;
