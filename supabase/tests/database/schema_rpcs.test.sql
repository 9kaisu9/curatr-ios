-- SQL-level test suite for #82's Schema RPCs: create_list, save_schema, load_schema and the
-- reconciliation apply_schema_fields does between a whole-draft payload and what is stored --
-- ADR-0002's Type lock, Field soft-delete, Option retire-vs-delete, and collision-on-restore
-- merging. Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(35);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888801', 'authenticated', 'authenticated', 'owner@schema.test'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888802', 'authenticated', 'authenticated', 'other@schema.test');

set role authenticated;
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

-- ---------------------------------------------------------------------------------------------
-- create_list
-- ---------------------------------------------------------------------------------------------

select lives_ok(
    $$ select create_list(
        '88888888-8888-8888-8888-888888888810'::uuid,
        'Restaurants',
        'Places worth going back to',
        '{"kind": "symbol", "name": "fork.knife", "icon_color": "black", "background_color": "white"}'::jsonb,
        'private',
        true,
        true,
        '[
            {"id": "88888888-8888-8888-8888-888888888820", "name": "Notes", "type": "text",
             "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
             "options": []},
            {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "single_select",
             "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null,
             "options": [
                {"id": "88888888-8888-8888-8888-888888888840", "name": "Italian", "retired": false, "position": 0},
                {"id": "88888888-8888-8888-8888-888888888841", "name": "Thai", "retired": false, "position": 1}
             ]},
            {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "number",
             "is_required": false, "position": 2, "lower_bound": 1, "upper_bound": 4,
             "options": []}
        ]'::jsonb
    ) $$,
    'the owner can create a List with its whole Schema in one call'
);

select is(
    (select account_id from list where id = '88888888-8888-8888-8888-888888888810'),
    '88888888-8888-8888-8888-888888888801'::uuid,
    'create_list owns the new List to the calling Account, not to a parameter'
);

select is(
    (select name || ' / ' || visibility::text || ' / ' || rating_required::text
     from list where id = '88888888-8888-8888-8888-888888888810'),
    'Restaurants / private / true',
    'create_list wrote the List identity and the Rating switch'
);

select is(
    (select count(*)::int from field where list_id = '88888888-8888-8888-8888-888888888810'),
    3,
    'create_list wrote every Field'
);

select is(
    (select lower_bound::int || '-' || upper_bound::int from field where id = '88888888-8888-8888-8888-888888888822'),
    '1-4',
    'create_list wrote a Number Field''s bounds'
);

select is(
    (select count(*)::int from field_option where field_id = '88888888-8888-8888-8888-888888888821'),
    2,
    'create_list wrote every Option'
);

-- A retried create after a lost reply must land on the same row rather than a second List. The
-- payload below differs deliberately: a retry is a no-op, not a re-apply.
select lives_ok(
    $$ select create_list(
        '88888888-8888-8888-8888-888888888810'::uuid,
        'Renamed By Retry', '', null, 'public', false, false, '[]'::jsonb
    ) $$,
    'a retried create_list with the same id is accepted'
);

select is(
    (select name || ' / ' || (select count(*)::int from field where list_id = '88888888-8888-8888-8888-888888888810')::text
     from list where id = '88888888-8888-8888-8888-888888888810'),
    'Restaurants / 3',
    'a retried create_list changes nothing — not the identity, not the Fields'
);

-- ---------------------------------------------------------------------------------------------
-- load_schema
-- ---------------------------------------------------------------------------------------------

select is(
    (select jsonb_array_length(load_schema('88888888-8888-8888-8888-888888888810') -> 'fields')),
    3,
    'load_schema returns every live Field'
);

select is(
    (select load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 0 ->> 'name'),
    'Notes',
    'load_schema returns Fields in position order'
);

select is(
    (select load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 1 -> 'options' -> 0 ->> 'name'),
    'Italian',
    'load_schema returns a Field''s Options in position order'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') ->> 'rating_required')::boolean),
    true,
    'load_schema returns the Rating switch'
);

-- ---------------------------------------------------------------------------------------------
-- Load-time metadata, computed from real Entries
-- ---------------------------------------------------------------------------------------------

-- Two Entries: one with a Notes value and an Italian Cuisine, one with nothing at all.
insert into entry (id, list_id, name)
values
    ('88888888-8888-8888-8888-888888888850', '88888888-8888-8888-8888-888888888810', 'Padella'),
    ('88888888-8888-8888-8888-888888888851', '88888888-8888-8888-8888-888888888810', 'Empty');

insert into field_value (entry_id, field_id, text_value)
values ('88888888-8888-8888-8888-888888888850', '88888888-8888-8888-8888-888888888820', 'Great pasta');

insert into field_value (entry_id, field_id, field_option_id)
values (
    '88888888-8888-8888-8888-888888888850',
    '88888888-8888-8888-8888-888888888821',
    '88888888-8888-8888-8888-888888888840'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 0 ->> 'has_values')::boolean),
    true,
    'load_schema reports has_values for a Field some Entry has written to'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 2 ->> 'has_values')::boolean),
    false,
    'load_schema reports has_values false for a Field nothing has written to'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 0 ->> 'missing_count')::int),
    1,
    'load_schema counts the Entries with no value in a Field'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 1 -> 'options' -> 0 ->> 'in_use')::boolean),
    true,
    'load_schema reports in_use for an Option some Entry holds'
);

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 1 -> 'options' -> 1 ->> 'in_use')::boolean),
    false,
    'load_schema reports in_use false for an Option nothing holds'
);

-- A soft-deleted Entry must not lock a Field's Type or keep an Option alive.
update entry set deleted_at = now() where id = '88888888-8888-8888-8888-888888888850';

select is(
    (select (load_schema('88888888-8888-8888-8888-888888888810') -> 'fields' -> 0 ->> 'has_values')::boolean),
    false,
    'load_schema counts live Entries only — a soft-deleted one stops locking a Field'
);

update entry set deleted_at = null where id = '88888888-8888-8888-8888-888888888850';

-- ---------------------------------------------------------------------------------------------
-- ADR-0002: the Type lock
-- ---------------------------------------------------------------------------------------------

-- Notes has values, so a Text-to-Number change is dropped; Price has none, so its own
-- Number-to-Date change applies. Cuisine widens Single-Select to Multi-Select, the one Type change
-- permitted past the lock. Every other change in the same call still lands.
select save_schema(
    '88888888-8888-8888-8888-888888888810'::uuid,
    true,
    true,
    '[
        {"id": "88888888-8888-8888-8888-888888888820", "name": "Tasting Notes", "type": "number",
         "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null, "options": []},
        {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "multi_select",
         "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null,
         "options": [
            {"id": "88888888-8888-8888-8888-888888888840", "name": "Italian", "retired": false, "position": 0},
            {"id": "88888888-8888-8888-8888-888888888841", "name": "Thai", "retired": false, "position": 1}
         ]},
        {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "date",
         "is_required": false, "position": 2, "lower_bound": null, "upper_bound": null, "options": []}
    ]'::jsonb
);

select is(
    (select type::text || ' / ' || name from field where id = '88888888-8888-8888-8888-888888888820'),
    'text / Tasting Notes',
    'a Field with values keeps its Type, and every other change in the same call still applies'
);

select is(
    (select type::text from field where id = '88888888-8888-8888-8888-888888888822'),
    'date',
    'a Field with no values yet is free to change Type'
);

select is(
    (select type::text from field where id = '88888888-8888-8888-8888-888888888821'),
    'multi_select',
    'Single-Select widens to Multi-Select even with values — the one permitted Type change'
);

-- ---------------------------------------------------------------------------------------------
-- Field soft-delete
-- ---------------------------------------------------------------------------------------------

select save_schema(
    '88888888-8888-8888-8888-888888888810'::uuid,
    true,
    true,
    '[
        {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "multi_select",
         "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
         "options": [
            {"id": "88888888-8888-8888-8888-888888888840", "name": "Italian", "retired": false, "position": 0},
            {"id": "88888888-8888-8888-8888-888888888841", "name": "Thai", "retired": false, "position": 1}
         ]},
        {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "date",
         "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null, "options": []}
    ]'::jsonb
);

select isnt(
    (select deleted_at from field where id = '88888888-8888-8888-8888-888888888820'),
    null,
    'a Field dropped from the draft soft-deletes rather than disappearing'
);

select is(
    (select count(*)::int from field_value where field_id = '88888888-8888-8888-8888-888888888820'),
    1,
    'soft-deleting a Field destroys none of its stored values'
);

select is(
    (select jsonb_array_length(load_schema('88888888-8888-8888-8888-888888888810') -> 'fields')),
    2,
    'load_schema does not hand back a soft-deleted Field'
);

-- ---------------------------------------------------------------------------------------------
-- Options: retire, outright delete, and collision-on-restore merging
-- ---------------------------------------------------------------------------------------------

-- Thai is in use by nothing, so dropping it from the draft removes it outright. Italian is in use,
-- so it retires instead and stays in the draft.
select save_schema(
    '88888888-8888-8888-8888-888888888810'::uuid,
    true,
    true,
    '[
        {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "multi_select",
         "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
         "options": [
            {"id": "88888888-8888-8888-8888-888888888840", "name": "Italian", "retired": true, "position": 0}
         ]},
        {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "date",
         "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null, "options": []}
    ]'::jsonb
);

select is(
    (select count(*)::int from field_option where id = '88888888-8888-8888-8888-888888888841'),
    0,
    'an Option nothing holds, dropped from the draft, is removed outright'
);

select is(
    (select retired::text from field_option where id = '88888888-8888-8888-8888-888888888840'),
    'true',
    'an in-use Option retires rather than being removed'
);

-- The restore-merge. A new live Option takes the retired one's name, and a second Entry picks it
-- up — with the first Entry holding both, which only a Multi-Select can do.
insert into field_option (id, field_id, name, position, retired)
values ('88888888-8888-8888-8888-888888888842', '88888888-8888-8888-8888-888888888821', 'Italian', 1, false);

insert into field_value (entry_id, field_id, field_option_id)
values
    ('88888888-8888-8888-8888-888888888850', '88888888-8888-8888-8888-888888888821', '88888888-8888-8888-8888-888888888842'),
    ('88888888-8888-8888-8888-888888888851', '88888888-8888-8888-8888-888888888821', '88888888-8888-8888-8888-888888888842');

-- `SchemaDraft.restoreOption` un-retires ...840 and drops the live twin ...842 from the draft,
-- which is exactly the payload below. ADR-0002: the twin's Entries move to the restored Option.
select save_schema(
    '88888888-8888-8888-8888-888888888810'::uuid,
    true,
    true,
    '[
        {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "multi_select",
         "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
         "options": [
            {"id": "88888888-8888-8888-8888-888888888840", "name": "Italian", "retired": false, "position": 0}
         ]},
        {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "date",
         "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null, "options": []}
    ]'::jsonb
);

select is(
    (select count(*)::int from field_option where id = '88888888-8888-8888-8888-888888888842'),
    0,
    'the live twin a restore absorbed is gone once its Entries have moved'
);

select is(
    (select count(*)::int from field_value
     where field_option_id = '88888888-8888-8888-8888-888888888840'
       and entry_id = '88888888-8888-8888-8888-888888888851'),
    1,
    'an Entry that held only the twin now holds the restored Option'
);

select is(
    (select count(*)::int from field_value
     where field_option_id = '88888888-8888-8888-8888-888888888840'
       and entry_id = '88888888-8888-8888-8888-888888888850'),
    1,
    'an Entry that held both ends up holding the restored Option once, not twice'
);

-- A Field whose only values sit on soft-deleted Entries reads as unlocked to the builder, so the
-- lock here has to agree: same live-Entries-only rule `load_schema`'s has_values uses. Notes (Text)
-- is soft-deleted above, so its one value is on a live Entry again by now — use Cuisine's Entry.
update entry set deleted_at = now() where id = '88888888-8888-8888-8888-888888888850';
update entry set deleted_at = now() where id = '88888888-8888-8888-8888-888888888851';

select save_schema(
    '88888888-8888-8888-8888-888888888810'::uuid,
    true,
    true,
    '[
        {"id": "88888888-8888-8888-8888-888888888821", "name": "Cuisine", "type": "text",
         "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
         "options": []},
        {"id": "88888888-8888-8888-8888-888888888822", "name": "Price", "type": "date",
         "is_required": false, "position": 1, "lower_bound": null, "upper_bound": null, "options": []}
    ]'::jsonb
);

select is(
    (select type::text from field where id = '88888888-8888-8888-8888-888888888821'),
    'text',
    'the Type lock counts live Entries only, matching the has_values the builder unlocked from'
);

update entry set deleted_at = null where id in (
    '88888888-8888-8888-8888-888888888850', '88888888-8888-8888-8888-888888888851'
);

-- ---------------------------------------------------------------------------------------------
-- A Field id that belongs to somewhere else, or to nothing any more
-- ---------------------------------------------------------------------------------------------

-- Notes was soft-deleted earlier. `load_schema` never hands a deleted Field back and a Field has no
-- in-product restore, so a draft naming one is a stale client — and writing it would silently lose
-- the save, since the row would be updated and then filtered straight back out.
select throws_ok(
    $$ select save_schema(
        '88888888-8888-8888-8888-888888888810'::uuid, true, false,
        '[{"id": "88888888-8888-8888-8888-888888888820", "name": "Notes", "type": "text",
           "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
           "options": []}]'::jsonb
    ) $$,
    'CT004',
    null,
    'a Schema naming a Field that has been deleted is refused rather than silently dropped'
);

-- A Field never moves between Lists, so the upsert leaves list_id alone. Without the guard, a
-- Schema naming another List's Field id would quietly update that List's row and leave this one
-- without the Field at all — a save that reports success and persists nothing visible.
select create_list(
    '88888888-8888-8888-8888-888888888811'::uuid, 'Second List', '', null, 'private', true, false, '[]'::jsonb
);

select throws_ok(
    $$ select save_schema(
        '88888888-8888-8888-8888-888888888811'::uuid, true, false,
        '[{"id": "88888888-8888-8888-8888-888888888822", "name": "Stolen", "type": "date",
           "is_required": false, "position": 0, "lower_bound": null, "upper_bound": null,
           "options": []}]'::jsonb
    ) $$,
    'CT003',
    null,
    'a Schema naming a Field that belongs to another List is refused'
);

select is(
    (select list_id from field where id = '88888888-8888-8888-8888-888888888822'),
    '88888888-8888-8888-8888-888888888810'::uuid,
    'and the Field stays where it was'
);

-- ---------------------------------------------------------------------------------------------
-- Another Account
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select throws_ok(
    $$ select load_schema('88888888-8888-8888-8888-888888888810'::uuid) $$,
    'CT002',
    null,
    'another Account''s load_schema is refused'
);

select throws_ok(
    $$ select save_schema('88888888-8888-8888-8888-888888888810'::uuid, false, false, '[]'::jsonb) $$,
    'CT002',
    null,
    'another Account''s save_schema is refused rather than silently persisting nothing'
);

select * from finish();
rollback;
