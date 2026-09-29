-- Local/test-only seed data. Stands in for a real SchemaRepository conformance (#38),
-- which doesn't exist yet -- mirrors AddEntryFixtures.swift's schema so later tickets
-- (starting with #65) have a fixed List/Schema to test the Entry-writing path against.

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

insert into list (id, account_id)
values ('33333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111');

-- Cuisine (Single-Select)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'single_select');

insert into field_option (id, field_id)
values
    ('a0000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-000000000001'),
    ('a0000000-0000-0000-0000-0000000000a2', 'a0000000-0000-0000-0000-000000000001'),
    ('a0000000-0000-0000-0000-0000000000a3', 'a0000000-0000-0000-0000-000000000001');

-- Price Level (Number, bounds 1-4)
insert into field (id, list_id, type, lower_bound, upper_bound)
values ('a0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333', 'number', 1, 4);

-- Visited On (Date)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'date');

-- Would Return (Boolean)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000004', '33333333-3333-3333-3333-333333333333', 'boolean');

-- Dietary Tags (Multi-Select)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000005', '33333333-3333-3333-3333-333333333333', 'multi_select');

insert into field_option (id, field_id)
values
    ('a0000000-0000-0000-0000-0000000005a1', 'a0000000-0000-0000-0000-000000000005'),
    ('a0000000-0000-0000-0000-0000000005a2', 'a0000000-0000-0000-0000-000000000005'),
    ('a0000000-0000-0000-0000-0000000005a3', 'a0000000-0000-0000-0000-000000000005');

-- Notes (Text)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000006', '33333333-3333-3333-3333-333333333333', 'text');

-- Menu Photos (Photo) -- no field_value row is ever written for this Field per #65's scope.
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000007', '33333333-3333-3333-3333-333333333333', 'photo');
