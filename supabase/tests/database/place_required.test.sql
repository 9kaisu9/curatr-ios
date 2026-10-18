-- SQL-level test suite for #136: a List that requires a Place on every Entry. The switch through
-- create_list, save_schema and load_schema, and what the server holds every writer of an Entry to.
-- Run with `supabase test db`. Fixtures are self-contained, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(15);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '13613613-6136-1361-3613-613613613601', 'authenticated', 'authenticated', 'owner@test.local');

set role authenticated;
set request.jwt.claims to '{"sub":"13613613-6136-1361-3613-613613613601","role":"authenticated"}';

-- The switch

select create_list(
    '13613613-6136-1361-3613-613613613610', 'Restaurants', '', null, 'private', true, false, '[]'::jsonb,
    true, true
);
select create_list(
    '13613613-6136-1361-3613-613613613611', 'Cafés', '', null, 'private', true, false, '[]'::jsonb, true
);
select create_list(
    '13613613-6136-1361-3613-613613613612', 'Books', '', null, 'private', true, false, '[]'::jsonb, false, true
);

select is(
    (load_schema('13613613-6136-1361-3613-613613613610'::uuid) -> 'places_required'),
    'true'::jsonb,
    'create_list requires a Place when asked'
);

select is(
    (load_schema('13613613-6136-1361-3613-613613613611'::uuid) -> 'places_required'),
    'false'::jsonb,
    'a List created without saying does not require a Place'
);

select is(
    (load_schema('13613613-6136-1361-3613-613613613612'::uuid) -> 'places_required'),
    'false'::jsonb,
    'a List without Places can''t require one'
);

-- save_entry

select throws_ok(
    $$select save_entry(
        '13613613-6136-1361-3613-613613613630', '13613613-6136-1361-3613-613613613610', 'Nowhere', null,
        '[]'::jsonb, '[]'::jsonb
    )$$,
    'CT017',
    null,
    'save_entry refuses an Entry without a Place in a List that requires one'
);

select throws_ok(
    $$select save_entry(
        '13613613-6136-1361-3613-613613613630', '13613613-6136-1361-3613-613613613610', 'Nowhere', null,
        '[]'::jsonb, '[]'::jsonb, '{}'::jsonb
    )$$,
    'CT017',
    null,
    'an empty Place is no Place'
);

select lives_ok(
    $$select save_entry(
        '13613613-6136-1361-3613-613613613631', '13613613-6136-1361-3613-613613613610', 'Padella', null,
        '[]'::jsonb, '[]'::jsonb, '{"latitude": 51.5055, "longitude": -0.0904, "name": "Padella"}'::jsonb
    )$$,
    'save_entry takes an Entry with a Place in a List that requires one'
);

-- Requiring Places later (ADR-0002)

select save_entry(
    '13613613-6136-1361-3613-613613613632', '13613613-6136-1361-3613-613613613611', 'Unplaced', null,
    '[]'::jsonb, '[]'::jsonb
);
select save_schema('13613613-6136-1361-3613-613613613611', true, false, '[]'::jsonb, true, true);

select is(
    (load_schema('13613613-6136-1361-3613-613613613611'::uuid) -> 'places_required'),
    'true'::jsonb,
    'save_schema requires a Place when asked'
);

select is(
    (select e -> 'place' from jsonb_array_elements(
        load_entries('13613613-6136-1361-3613-613613613611'::uuid)) as e where e ->> 'name' = 'Unplaced'),
    'null'::jsonb,
    'an Entry recorded before Places were required is left without one'
);

select lives_ok(
    $$select update_entry('13613613-6136-1361-3613-613613613632', 'Still unplaced', null, '{}', '[]'::jsonb)$$,
    'a client that doesn''t send a Place can still edit an Entry recorded without one'
);

select throws_ok(
    $$select update_entry(
        '13613613-6136-1361-3613-613613613632', 'Still unplaced', null, '{}', '[]'::jsonb, null, '{}'::jsonb
    )$$,
    'CT017',
    null,
    'an Entry recorded without a Place is not exempt: an edit that speaks for its Place must give one'
);

-- update_entry

select throws_ok(
    $$select update_entry(
        '13613613-6136-1361-3613-613613613631', 'Padella', null, '{}', '[]'::jsonb, null, '{}'::jsonb
    )$$,
    'CT017',
    null,
    'update_entry refuses to clear a required Place'
);

select lives_ok(
    $$select update_entry(
        '13613613-6136-1361-3613-613613613631', 'Padella', null, '{}', '[]'::jsonb, null,
        '{"latitude": 51.52, "longitude": -0.08, "name": "Padella Shoreditch"}'::jsonb
    )$$,
    'update_entry replaces a required Place'
);

-- Clients that predate the switch

select save_schema('13613613-6136-1361-3613-613613613610', true, false, '[]'::jsonb, true);

select is(
    (load_schema('13613613-6136-1361-3613-613613613610'::uuid) -> 'places_required'),
    'true'::jsonb,
    'a save_schema that doesn''t say leaves a Place required'
);

select save_schema('13613613-6136-1361-3613-613613613610', true, false, '[]'::jsonb, false);

select is(
    (load_schema('13613613-6136-1361-3613-613613613610'::uuid) -> 'places_required'),
    'false'::jsonb,
    'switching Places off stops requiring them, even from a client that doesn''t know the switch'
);

select lives_ok(
    $$select save_entry(
        '13613613-6136-1361-3613-613613613633', '13613613-6136-1361-3613-613613613610', 'Anywhere', null,
        '[]'::jsonb, '[]'::jsonb
    )$$,
    'with Places off, an Entry needs no Place'
);

select * from finish();
rollback;
