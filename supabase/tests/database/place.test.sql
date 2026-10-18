-- SQL-level test suite for #134's Place: the List's "uses Places" switch through create_list,
-- save_schema and load_schema, and an Entry's Place through save_entry, update_entry and
-- load_entries. Run with `supabase test db`. Fixtures are self-contained, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(24);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '13413413-4134-1341-3413-413413413401', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '13413413-4134-1341-3413-413413413402', 'authenticated', 'authenticated', 'editor@test.local'),
    ('00000000-0000-0000-0000-000000000000', '13413413-4134-1341-3413-413413413403', 'authenticated', 'authenticated', 'watcher@test.local');

set role authenticated;
set request.jwt.claims to '{"sub":"13413413-4134-1341-3413-413413413401","role":"authenticated"}';

-- The switch

select create_list(
    '13413413-4134-1341-3413-413413413410', 'Restaurants', '', null, 'private', true, false, '[]'::jsonb, true
);
select create_list(
    '13413413-4134-1341-3413-413413413411', 'Books', '', null, 'private', true, false, '[]'::jsonb
);

select is(
    (load_schema('13413413-4134-1341-3413-413413413410'::uuid) -> 'places_enabled'),
    'true'::jsonb,
    'create_list switches Places on when asked'
);

select is(
    (load_schema('13413413-4134-1341-3413-413413413411'::uuid) -> 'places_enabled'),
    'false'::jsonb,
    'a List created without saying uses no Places'
);

-- save_entry

select save_entry(
    '13413413-4134-1341-3413-413413413430', '13413413-4134-1341-3413-413413413410', 'Padella', null,
    '[]'::jsonb, '[]'::jsonb,
    '{"latitude": 51.5055, "longitude": -0.0904, "name": "Padella", "address": "6 Southwark St, London SE1 1TQ"}'::jsonb
);

select is(
    (select e -> 'place' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Padella'),
    '{"latitude": 51.5055, "longitude": -0.0904, "name": "Padella", "address": "6 Southwark St, London SE1 1TQ"}'::jsonb,
    'save_entry stores the Place, and load_entries returns it'
);

select save_entry(
    '13413413-4134-1341-3413-413413413431', '13413413-4134-1341-3413-413413413410', 'Viewpoint', null,
    '[]'::jsonb, '[]'::jsonb, '{"latitude": 51.5, "longitude": -0.1}'::jsonb
);

select is(
    (select e -> 'place' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Viewpoint'),
    '{"latitude": 51.5, "longitude": -0.1, "name": null, "address": null}'::jsonb,
    'a Place may be just a point'
);

select save_entry(
    '13413413-4134-1341-3413-413413413432', '13413413-4134-1341-3413-413413413410', 'Nowhere', null,
    '[]'::jsonb, '[]'::jsonb
);

select is(
    (select e -> 'place' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Nowhere'),
    'null'::jsonb,
    'an Entry saved without a Place has none'
);

select save_entry(
    '13413413-4134-1341-3413-413413413433', '13413413-4134-1341-3413-413413413411', 'Dune', null,
    '[]'::jsonb, '[]'::jsonb, '{"latitude": 1, "longitude": 2, "name": "Somewhere"}'::jsonb
);

select is(
    (select place_latitude from entry where id = '13413413-4134-1341-3413-413413413433'),
    null,
    'save_entry ignores a Place sent to a List that does not use Places'
);

-- Checks on what a Place may hold

select throws_ok(
    $$ select save_entry(
        '13413413-4134-1341-3413-413413413434', '13413413-4134-1341-3413-413413413410', 'Bad', null,
        '[]'::jsonb, '[]'::jsonb, '{"latitude": 91, "longitude": 0}'::jsonb
    ) $$,
    '23514',
    null,
    'a latitude outside -90..90 is refused'
);

select throws_ok(
    $$ select save_entry(
        '13413413-4134-1341-3413-413413413434', '13413413-4134-1341-3413-413413413410', 'Bad', null,
        '[]'::jsonb, '[]'::jsonb, '{"latitude": 0, "longitude": 181}'::jsonb
    ) $$,
    '23514',
    null,
    'a longitude outside -180..180 is refused'
);

select throws_ok(
    $$ select save_entry(
        '13413413-4134-1341-3413-413413413434', '13413413-4134-1341-3413-413413413410', 'Bad', null,
        '[]'::jsonb, '[]'::jsonb, '{"name": "Padella"}'::jsonb
    ) $$,
    '23514',
    null,
    'a Place with a name but no point is refused'
);

select throws_ok(
    format(
        $$ select save_entry(
            '13413413-4134-1341-3413-413413413434', '13413413-4134-1341-3413-413413413410', 'Bad', null,
            '[]'::jsonb, '[]'::jsonb, '{"latitude": 0, "longitude": 0, "name": "%s"}'::jsonb
        ) $$,
        repeat('x', 201)
    ),
    '23514',
    null,
    'a Place name over 200 characters is refused'
);

select throws_ok(
    format(
        $$ select save_entry(
            '13413413-4134-1341-3413-413413413434', '13413413-4134-1341-3413-413413413410', 'Bad', null,
            '[]'::jsonb, '[]'::jsonb, '{"latitude": 0, "longitude": 0, "address": "%s"}'::jsonb
        ) $$,
        repeat('x', 501)
    ),
    '23514',
    null,
    'a Place address over 500 characters is refused'
);

-- update_entry

select update_entry(
    '13413413-4134-1341-3413-413413413430', 'Padella', null, '{}'::uuid[], '[]'::jsonb, null
);

select is(
    (select place_name from entry where id = '13413413-4134-1341-3413-413413413430'),
    'Padella',
    'update_entry leaves the Place as it is when the caller says nothing about it'
);

select update_entry(
    '13413413-4134-1341-3413-413413413430', 'Padella', null, '{}'::uuid[], '[]'::jsonb, null,
    '{"latitude": 51.5128, "longitude": -0.1318, "name": "Padella Shoreditch"}'::jsonb
);

select is(
    (select jsonb_build_object('name', place_name, 'address', place_address, 'latitude', place_latitude)
     from entry where id = '13413413-4134-1341-3413-413413413430'),
    '{"name": "Padella Shoreditch", "address": null, "latitude": 51.5128}'::jsonb,
    'update_entry replaces the whole Place, address included'
);

select update_entry(
    '13413413-4134-1341-3413-413413413430', 'Padella', null, '{}'::uuid[], '[]'::jsonb, null, '{}'::jsonb
);

select is(
    (select place_latitude from entry where id = '13413413-4134-1341-3413-413413413430'),
    null,
    'update_entry with an empty Place clears it'
);

-- Places switched off

select save_schema('13413413-4134-1341-3413-413413413410', true, false, '[]'::jsonb, false);

select is(
    (load_schema('13413413-4134-1341-3413-413413413410'::uuid) -> 'places_enabled'),
    'false'::jsonb,
    'save_schema switches Places off'
);

select is(
    (select e -> 'place' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Viewpoint'),
    'null'::jsonb,
    'load_entries hides Places while the List has them off'
);

select is(
    (select place_latitude from entry where id = '13413413-4134-1341-3413-413413413431'),
    51.5::double precision,
    'switching Places off discards nothing'
);

select update_entry(
    '13413413-4134-1341-3413-413413413431', 'Viewpoint', null, '{}'::uuid[], '[]'::jsonb, null, '{}'::jsonb
);

select is(
    (select place_latitude from entry where id = '13413413-4134-1341-3413-413413413431'),
    51.5::double precision,
    'update_entry leaves a Place alone while the List has Places off'
);

select save_schema('13413413-4134-1341-3413-413413413410', true, false, '[]'::jsonb);

select is(
    (load_schema('13413413-4134-1341-3413-413413413410'::uuid) -> 'places_enabled'),
    'false'::jsonb,
    'save_schema without the switch leaves it as it is'
);

select save_schema('13413413-4134-1341-3413-413413413410', true, false, '[]'::jsonb, true);

select is(
    (select e -> 'place' -> 'latitude' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Viewpoint'),
    '51.5'::jsonb,
    'switching Places back on shows them again'
);

-- Everywhere else an Entry is read

select is(
    (select e -> 'entry' -> 'place' -> 'latitude' from jsonb_array_elements(load_recent_entries(10)) as e
     where e -> 'entry' ->> 'name' = 'Viewpoint'),
    '51.5'::jsonb,
    'load_recent_entries carries the Place'
);

reset role;

insert into list_grant (list_id, account_id, permission)
values
    ('13413413-4134-1341-3413-413413413410', '13413413-4134-1341-3413-413413413402', 'edit'),
    ('13413413-4134-1341-3413-413413413410', '13413413-4134-1341-3413-413413413403', 'view');

set role authenticated;
set request.jwt.claims to '{"sub":"13413413-4134-1341-3413-413413413402","role":"authenticated"}';

select update_entry(
    '13413413-4134-1341-3413-413413413431', 'Viewpoint', null, '{}'::uuid[], '[]'::jsonb, null,
    '{"latitude": 51.6, "longitude": -0.1, "name": "Primrose Hill"}'::jsonb
);

set request.jwt.claims to '{"sub":"13413413-4134-1341-3413-413413413403","role":"authenticated"}';

select is(
    (select e -> 'place' ->> 'name' from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e ->> 'name' = 'Viewpoint'),
    'Primrose Hill',
    'an edit grant-holder can change a Place, and a view grant-holder sees it'
);

set request.jwt.claims to '{"sub":"13413413-4134-1341-3413-413413413402","role":"authenticated"}';

select is(
    (select count(*) from jsonb_array_elements(
        load_entries('13413413-4134-1341-3413-413413413410'::uuid)) as e where e -> 'place' is not null and e -> 'place' <> 'null'::jsonb)::integer,
    1,
    'an edit grant-holder sees the List''s Places (Padella''s was cleared above)'
);

reset role;

select is(
    (select e -> 'place' -> 'latitude' from jsonb_array_elements(
        shared_list_preview('13413413-4134-1341-3413-413413413410'::uuid, 'view') -> 'entries') as e
     where e ->> 'name' = 'Viewpoint'),
    '51.6'::jsonb,
    'a shared List''s preview carries the Place'
);

select * from finish();
rollback;
