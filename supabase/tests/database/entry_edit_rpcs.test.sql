-- SQL-level test suite for #84's Entry read/edit/delete RPCs: load_entries, update_entry,
-- delete_entry. Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(22);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888801', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888802', 'authenticated', 'authenticated', 'other@test.local');

insert into list (name, id, account_id)
values ('List', '88888888-8888-8888-8888-888888888810', '88888888-8888-8888-8888-888888888801');

-- Notes (text), Tags (multi_select, two Options, the second at position 0), Gone (deleted Field).
insert into field (id, list_id, type, position, deleted_at)
values
    ('88888888-8888-8888-8888-888888888820', '88888888-8888-8888-8888-888888888810', 'text', 0, null),
    ('88888888-8888-8888-8888-888888888821', '88888888-8888-8888-8888-888888888810', 'multi_select', 1, null),
    ('88888888-8888-8888-8888-888888888822', '88888888-8888-8888-8888-888888888810', 'boolean', 2, now());

insert into field_option (id, field_id, position)
values
    ('88888888-8888-8888-8888-888888888840', '88888888-8888-8888-8888-888888888821', 1),
    ('88888888-8888-8888-8888-888888888841', '88888888-8888-8888-8888-888888888821', 0);

insert into entry (id, list_id, name, rating, created_at)
values
    ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888810', 'Older', 7.5, now() - interval '1 day'),
    ('88888888-8888-8888-8888-888888888831', '88888888-8888-8888-8888-888888888810', 'Newer', null, now());

insert into entry (id, list_id, name, deleted_at)
values ('88888888-8888-8888-8888-888888888832', '88888888-8888-8888-8888-888888888810', 'Deleted', now());

insert into field_value (entry_id, field_id, field_option_id, text_value, boolean_value)
values
    ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888820', null, 'hello', null),
    ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888821', '88888888-8888-8888-8888-888888888840', null, null),
    ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888821', '88888888-8888-8888-8888-888888888841', null, null),
    ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888822', null, null, true);

set role authenticated;
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

-- load_entries

select is(
    (select jsonb_agg(e ->> 'name') from jsonb_array_elements(
        load_entries('88888888-8888-8888-8888-888888888810'::uuid)) as e),
    '["Newer", "Older"]'::jsonb,
    'load_entries returns live Entries only, newest first'
);

select is(
    (select e -> 'rating' from jsonb_array_elements(
        load_entries('88888888-8888-8888-8888-888888888810'::uuid)) as e where e ->> 'name' = 'Older'),
    '7.5'::jsonb,
    'load_entries carries the Rating'
);

select is(
    (select jsonb_agg(v ->> 'field_id' order by v ->> 'field_id') from jsonb_array_elements(
        load_entries('88888888-8888-8888-8888-888888888810'::uuid)) as e,
        jsonb_array_elements(e -> 'values') as v where e ->> 'name' = 'Older'),
    '["88888888-8888-8888-8888-888888888820", "88888888-8888-8888-8888-888888888821", "88888888-8888-8888-8888-888888888821"]'::jsonb,
    'load_entries leaves out a deleted Field''s values'
);

select is(
    (select jsonb_agg(v ->> 'field_option_id') from jsonb_array_elements(
        load_entries('88888888-8888-8888-8888-888888888810'::uuid)) as e,
        jsonb_array_elements(e -> 'values') as v
        where e ->> 'name' = 'Older' and v ->> 'type' = 'multi_select'),
    '["88888888-8888-8888-8888-888888888841", "88888888-8888-8888-8888-888888888840"]'::jsonb,
    'load_entries orders a Multi-Select''s values by Option position and labels each with its Field''s current Type'
);

select is(
    (select e -> 'values' from jsonb_array_elements(
        load_entries('88888888-8888-8888-8888-888888888810'::uuid)) as e where e ->> 'name' = 'Newer'),
    '[]'::jsonb,
    'an Entry with no values loads with an empty values array'
);

-- update_entry

select lives_ok(
    $$ select update_entry(
        '88888888-8888-8888-8888-888888888830'::uuid,
        'Older, renamed',
        null,
        array['88888888-8888-8888-8888-888888888820', '88888888-8888-8888-8888-888888888821']::uuid[],
        '[{"field_id": "88888888-8888-8888-8888-888888888821", "field_option_id": "88888888-8888-8888-8888-888888888841"}]'::jsonb
    ) $$,
    'the owner can update their own Entry'
);

select is(
    (select name || '/' || coalesce(rating::text, 'unrated') from entry where id = '88888888-8888-8888-8888-888888888830'),
    'Older, renamed/unrated',
    'update_entry replaced the Name and cleared the Rating'
);

select is(
    (select count(*)::int from field_value
     where entry_id = '88888888-8888-8888-8888-888888888830' and field_id = '88888888-8888-8888-8888-888888888820'),
    0,
    'a covered Field the edit cleared has no value left'
);

select is(
    (select array_agg(field_option_id) from field_value
     where entry_id = '88888888-8888-8888-8888-888888888830' and field_id = '88888888-8888-8888-8888-888888888821'),
    array['88888888-8888-8888-8888-888888888841']::uuid[],
    'a covered Field''s values were replaced by the edit''s'
);

select is(
    (select boolean_value from field_value
     where entry_id = '88888888-8888-8888-8888-888888888830' and field_id = '88888888-8888-8888-8888-888888888822'),
    true,
    'a value for a Field the edit did not cover is kept'
);

select ok(
    (select updated_at > created_at from entry where id = '88888888-8888-8888-8888-888888888830'),
    'update_entry bumps updated_at'
);

select throws_ok(
    $$ select update_entry(
        '88888888-8888-8888-8888-888888888832'::uuid, 'Revived', null, '{}'::uuid[], '[]'::jsonb
    ) $$,
    'CT005',
    null,
    'a deleted Entry cannot be updated'
);

select throws_ok(
    $$ select update_entry(
        '88888888-8888-8888-8888-888888888899'::uuid, 'Nobody', null, '{}'::uuid[], '[]'::jsonb
    ) $$,
    'CT005',
    null,
    'an Entry that does not exist cannot be updated'
);

-- A draft laid out before a Field was deleted, or naming a Field from another List, writes
-- nothing for that Field and doesn't fail the save.
insert into list (name, id, account_id)
values ('List', '88888888-8888-8888-8888-888888888811', '88888888-8888-8888-8888-888888888801');
insert into field (id, list_id, type)
values ('88888888-8888-8888-8888-888888888823', '88888888-8888-8888-8888-888888888811', 'text');

select lives_ok(
    $$ select update_entry(
        '88888888-8888-8888-8888-888888888830'::uuid,
        'Older, renamed',
        null,
        array['88888888-8888-8888-8888-888888888820', '88888888-8888-8888-8888-888888888821',
              '88888888-8888-8888-8888-888888888822', '88888888-8888-8888-8888-888888888823']::uuid[],
        '[{"field_id": "88888888-8888-8888-8888-888888888821", "field_option_id": "88888888-8888-8888-8888-888888888841"},
          {"field_id": "88888888-8888-8888-8888-888888888822", "boolean_value": false},
          {"field_id": "88888888-8888-8888-8888-888888888823", "text_value": "stray"}]'::jsonb
    ) $$,
    'an edit naming a deleted or foreign Field still saves'
);

select is(
    (select array_agg(coalesce(boolean_value::text, text_value, 'option') order by field_id) from field_value
     where entry_id = '88888888-8888-8888-8888-888888888830'),
    array['option', 'true']::text[],
    'a deleted Field''s stored value is untouched and a foreign Field gets no value'
);

-- delete_entry

select lives_ok(
    $$ select delete_entry('88888888-8888-8888-8888-888888888831'::uuid) $$,
    'the owner can delete their own Entry'
);

select ok(
    (select deleted_at is not null from entry where id = '88888888-8888-8888-8888-888888888831'),
    'delete_entry soft-deletes: the row stays, marked deleted'
);

select lives_ok(
    $$ select delete_entry('88888888-8888-8888-8888-888888888831'::uuid) $$,
    'deleting an already-deleted Entry again is safe, so a retried delete succeeds'
);

-- Another Account

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is(
    load_entries('88888888-8888-8888-8888-888888888810'::uuid),
    '[]'::jsonb,
    'another Account loads no Entries from a List it cannot see'
);

select throws_ok(
    $$ select update_entry(
        '88888888-8888-8888-8888-888888888830'::uuid, 'Hijacked', null,
        array['88888888-8888-8888-8888-888888888820']::uuid[], '[]'::jsonb
    ) $$,
    'CT005',
    null,
    'another Account cannot update the Entry'
);

select throws_ok(
    $$ select delete_entry('88888888-8888-8888-8888-888888888830'::uuid) $$,
    'CT005',
    null,
    'another Account cannot delete the Entry'
);

reset role;

select is(
    (select name || '/' || (deleted_at is null)::text from entry where id = '88888888-8888-8888-8888-888888888830'),
    'Older, renamed/true',
    'the other Account''s attempts left the Entry untouched'
);

select * from finish();
rollback;
