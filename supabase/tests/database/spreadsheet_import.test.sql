-- #250: Spreadsheet Import, server side. Only a List's owner with Curatr Pro may import, a whole
-- file is saved all or nothing, a file past the Entry ceiling is refused whole, and Undo Import
-- removes exactly what it names. Plus "Date added" on load_entries, for the owner alone. Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql.
--
-- Accounts: 01 owns the List and subscribes; 02 owns a List without Curatr Pro; 03 holds an edit
-- grant on 01's List and subscribes too.
begin;
create extension if not exists pgtap;

select plan(17);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '25025025-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'pro@import.test'),
    ('00000000-0000-0000-0000-000000000000', '25025025-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'free@import.test'),
    ('00000000-0000-0000-0000-000000000000', '25025025-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'editor@import.test');

set role authenticated;
set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000001","role":"authenticated"}';
select create_list('25025025-0000-0000-0000-000000000101'::uuid, 'Restaurants', '', null, 'public', true, false, '[]'::jsonb);
set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000002","role":"authenticated"}';
select create_list('25025025-0000-0000-0000-000000000201'::uuid, 'Free', '', null, 'private', true, false, '[]'::jsonb);

reset role;
insert into field (id, list_id, type, name, position)
values ('25025025-0000-0000-0000-000000000111', '25025025-0000-0000-0000-000000000101', 'text', 'Cuisine', 0);
update list set places_enabled = true where id = '25025025-0000-0000-0000-000000000101';
insert into list_grant (list_id, account_id, permission)
values ('25025025-0000-0000-0000-000000000101', '25025025-0000-0000-0000-000000000003', 'edit');
select record_app_store_subscription(
    '25025025-0000-0000-0000-000000000001', 'otx-250-1', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '20 days', null, null, now()
);
select record_app_store_subscription(
    '25025025-0000-0000-0000-000000000003', 'otx-250-3', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '20 days', null, null, now()
);

-- ---------------------------------------------------------------------------------------------
-- Who may import
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000002","role":"authenticated"}';

select throws_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000201'::uuid,
       '[{"entry_id": "25025025-0000-0000-0000-000000000901", "name": "Free"}]'::jsonb) $$,
    'CT023',
    'spreadsheet_import_not_allowed',
    'an owner without Curatr Pro can''t import'
);

select throws_ok(
    $$ select spreadsheet_import_room('25025025-0000-0000-0000-000000000201'::uuid) $$,
    'CT023',
    'spreadsheet_import_not_allowed',
    'nor read the room left for one'
);

set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000003","role":"authenticated"}';

select throws_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid,
       '[{"entry_id": "25025025-0000-0000-0000-000000000902", "name": "Editor"}]'::jsonb) $$,
    'CT023',
    'spreadsheet_import_not_allowed',
    'an edit grant-holder can''t import into someone else''s List, Curatr Pro or not'
);

select throws_ok(
    $$ select spreadsheet_import_room('25025025-0000-0000-0000-000000000101'::uuid) $$,
    'CT023',
    'spreadsheet_import_not_allowed',
    'nor learn how much room its owner has left (ADR-0005)'
);

-- ---------------------------------------------------------------------------------------------
-- The owner with Curatr Pro imports
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000001","role":"authenticated"}';

select lives_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid, '[
        {"entry_id": "25025025-0000-0000-0000-000000000301", "name": "Padella", "rating": 9.5, "favorite": true,
         "field_values": [{"field_id": "25025025-0000-0000-0000-000000000111", "text_value": "Italian"}],
         "place": {"latitude": 51.505, "longitude": -0.09, "name": "Padella"}},
        {"entry_id": "25025025-0000-0000-0000-000000000302", "name": "Bao", "rating": null,
         "field_values": [], "place": null, "favorite": false}
    ]'::jsonb) $$,
    'the owner with Curatr Pro imports a file'
);

select results_eq(
    $$ select name, rating, favorite, place_name from entry
       where list_id = '25025025-0000-0000-0000-000000000101' order by name $$,
    $$ values ('Bao'::text, null::numeric, false, null::text), ('Padella', 9.5, true, 'Padella') $$,
    'every row becomes an Entry, with its Rating, Favorite and Place'
);

select is(
    (select text_value from field_value where entry_id = '25025025-0000-0000-0000-000000000301'),
    'Italian',
    'and its Field values'
);

select lives_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid,
       '[{"entry_id": "25025025-0000-0000-0000-000000000301", "name": "Padella"}]'::jsonb) $$,
    'a retried import, after a lost reply, is accepted'
);

select is(
    (select count(*)::int from entry where list_id = '25025025-0000-0000-0000-000000000101'),
    2,
    'and adds nothing twice'
);

-- ---------------------------------------------------------------------------------------------
-- All or nothing, and the Entry ceiling
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid, '[
        {"entry_id": "25025025-0000-0000-0000-000000000303", "name": "Good"},
        {"entry_id": "25025025-0000-0000-0000-000000000304", "name": "Bad",
         "field_values": [{"field_id": "25025025-0000-0000-0000-000000000999", "text_value": "no such Field"}]}
    ]'::jsonb) $$,
    '23503',
    null,
    'a row that fails to save fails the whole import'
);

select is(
    (select count(*)::int from entry where id = '25025025-0000-0000-0000-000000000303'),
    0,
    'and leaves none of its Entries behind'
);

reset role;
update app_config set entry_cap = 4;
set role authenticated;

select is(
    spreadsheet_import_room('25025025-0000-0000-0000-000000000101'::uuid),
    2,
    'the room left is the ceiling less every Entry the owner holds'
);

select throws_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid, '[
        {"entry_id": "25025025-0000-0000-0000-000000000305", "name": "One"},
        {"entry_id": "25025025-0000-0000-0000-000000000306", "name": "Two"},
        {"entry_id": "25025025-0000-0000-0000-000000000307", "name": "Three"}
    ]'::jsonb) $$,
    'CT001',
    'entry_cap_reached',
    'a file that would pass the ceiling is refused whole, with the ceiling''s own code'
);

reset role;
update app_config set entry_cap = 2;
set role authenticated;

select lives_ok(
    $$ select import_entries('25025025-0000-0000-0000-000000000101'::uuid, '[
        {"entry_id": "25025025-0000-0000-0000-000000000301", "name": "Padella"},
        {"entry_id": "25025025-0000-0000-0000-000000000302", "name": "Bao"}
    ]'::jsonb) $$,
    'a retried import at the ceiling counts only Entries it hasn''t saved yet, so it adds nothing and isn''t refused'
);

reset role;
update app_config set entry_cap = 10000;
set role authenticated;

-- ---------------------------------------------------------------------------------------------
-- Undo Import, and Date added
-- ---------------------------------------------------------------------------------------------

select save_entry(
    '25025025-0000-0000-0000-000000000310', '25025025-0000-0000-0000-000000000101', 'Typed', null, '[]'::jsonb
);
select undo_spreadsheet_import(
    '25025025-0000-0000-0000-000000000101'::uuid,
    array['25025025-0000-0000-0000-000000000301', '25025025-0000-0000-0000-000000000302']::uuid[]
);

select results_eq(
    $$ select name from entry where list_id = '25025025-0000-0000-0000-000000000101' and deleted_at is null $$,
    $$ values ('Typed'::text) $$,
    'Undo Import removes exactly the imported Entries, and nothing else'
);

select ok(
    (select bool_and(e ? 'added_at') from jsonb_array_elements(
        load_entries('25025025-0000-0000-0000-000000000101'::uuid)) as e),
    'load_entries says when each Entry was added, to the owner'
);

reset role;
update app_config set entry_cap = 10000;
set role authenticated;
set request.jwt.claims to '{"sub":"25025025-0000-0000-0000-000000000003","role":"authenticated"}';

select results_eq(
    $$ select e ->> 'name', e ? 'added_at' from jsonb_array_elements(
       load_entries('25025025-0000-0000-0000-000000000101'::uuid)) as e $$,
    $$ values ('Typed'::text, false) $$,
    'but not to anyone else who can see the List'
);

select * from finish();
rollback;
