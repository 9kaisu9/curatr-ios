-- SQL-level test suite for #192's Favorite: the mark through save_entry, update_entry and the
-- one-tap set_entry_favorite, who may set it, and everywhere an Entry is read. Run with
-- `supabase test db`. Fixtures are self-contained, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(18);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '19219219-2192-1921-9219-219219219201', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '19219219-2192-1921-9219-219219219202', 'authenticated', 'authenticated', 'editor@test.local'),
    ('00000000-0000-0000-0000-000000000000', '19219219-2192-1921-9219-219219219203', 'authenticated', 'authenticated', 'viewer@test.local'),
    ('00000000-0000-0000-0000-000000000000', '19219219-2192-1921-9219-219219219204', 'authenticated', 'authenticated', 'stranger@test.local');

set role authenticated;
set request.jwt.claims to '{"sub":"19219219-2192-1921-9219-219219219201","role":"authenticated"}';

select create_list(
    '19219219-2192-1921-9219-219219219210', 'Restaurants', '', null, 'private', true, false, '[]'::jsonb
);

-- save_entry

select save_entry(
    '19219219-2192-1921-9219-219219219230', '19219219-2192-1921-9219-219219219210', 'Padella', null,
    '[]'::jsonb
);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219230'),
    false,
    'an Entry saved without saying is not a Favorite'
);

select save_entry(
    '19219219-2192-1921-9219-219219219231', '19219219-2192-1921-9219-219219219210', 'Bao', 6.0,
    '[]'::jsonb, '[]'::jsonb, null, true
);

select is(
    (select e -> 'favorite' from jsonb_array_elements(
        load_entries('19219219-2192-1921-9219-219219219210'::uuid)) as e where e ->> 'name' = 'Bao'),
    'true'::jsonb,
    'save_entry stores the mark, and load_entries returns it'
);

select is(
    (select e -> 'favorite' from jsonb_array_elements(
        load_entries('19219219-2192-1921-9219-219219219210'::uuid)) as e where e ->> 'name' = 'Padella'),
    'false'::jsonb,
    'load_entries returns an Entry that is not a Favorite as false'
);

-- update_entry

select update_entry(
    '19219219-2192-1921-9219-219219219231', 'Bao', 6.0, '{}'::uuid[], '[]'::jsonb, null, null
);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219231'),
    true,
    'update_entry leaves the mark as it is when the caller says nothing about it'
);

select update_entry(
    '19219219-2192-1921-9219-219219219231', 'Bao', 6.0, '{}'::uuid[], '[]'::jsonb, null, null, false
);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219231'),
    false,
    'update_entry clears the mark when told to'
);

select update_entry(
    '19219219-2192-1921-9219-219219219231', 'Bao', 6.0, '{}'::uuid[], '[]'::jsonb, null, null, true
);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219231'),
    true,
    'update_entry sets the mark when told to'
);

-- set_entry_favorite: the owner

reset role;
update entry set updated_at = '2026-01-01T00:00:00Z' where id = '19219219-2192-1921-9219-219219219230';
set role authenticated;

select set_entry_favorite('19219219-2192-1921-9219-219219219230', true);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219230'),
    true,
    'set_entry_favorite sets the mark for the owner'
);

select is(
    (select updated_at from entry where id = '19219219-2192-1921-9219-219219219230'),
    '2026-01-01T00:00:00Z'::timestamptz,
    'set_entry_favorite is not an edit: updated_at is unchanged'
);

select set_entry_favorite('19219219-2192-1921-9219-219219219230', false);

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219230'),
    false,
    'set_entry_favorite clears the mark'
);

-- Grant-holders and strangers

reset role;

insert into list_grant (list_id, account_id, permission)
values
    ('19219219-2192-1921-9219-219219219210', '19219219-2192-1921-9219-219219219202', 'edit'),
    ('19219219-2192-1921-9219-219219219210', '19219219-2192-1921-9219-219219219203', 'view');

set role authenticated;
set request.jwt.claims to '{"sub":"19219219-2192-1921-9219-219219219202","role":"authenticated"}';

select set_entry_favorite('19219219-2192-1921-9219-219219219230', true);

set request.jwt.claims to '{"sub":"19219219-2192-1921-9219-219219219203","role":"authenticated"}';

select is(
    (select e -> 'favorite' from jsonb_array_elements(
        load_entries('19219219-2192-1921-9219-219219219210'::uuid)) as e where e ->> 'name' = 'Padella'),
    'true'::jsonb,
    'an edit grant-holder can set the mark, and a view grant-holder sees it'
);

select throws_ok(
    $$ select set_entry_favorite('19219219-2192-1921-9219-219219219230', false) $$,
    'CT005',
    null,
    'a view grant-holder cannot set the mark'
);

set request.jwt.claims to '{"sub":"19219219-2192-1921-9219-219219219204","role":"authenticated"}';

select throws_ok(
    $$ select set_entry_favorite('19219219-2192-1921-9219-219219219230', false) $$,
    'CT005',
    null,
    'an Account with no access cannot set the mark'
);

set request.jwt.claims to '{"sub":"19219219-2192-1921-9219-219219219201","role":"authenticated"}';

select is(
    (select favorite from entry where id = '19219219-2192-1921-9219-219219219230'),
    true,
    'a refused set_entry_favorite changes nothing'
);

select delete_entry('19219219-2192-1921-9219-219219219231');

select throws_ok(
    $$ select set_entry_favorite('19219219-2192-1921-9219-219219219231', false) $$,
    'CT005',
    null,
    'a deleted Entry cannot be marked'
);

select throws_ok(
    $$ select set_entry_favorite('19219219-2192-1921-9219-219219219299', true) $$,
    'CT005',
    null,
    'an Entry that does not exist cannot be marked'
);

-- Everywhere else an Entry is read

select is(
    (select e -> 'entry' -> 'favorite' from jsonb_array_elements(load_recent_entries(10)) as e
     where e -> 'entry' ->> 'name' = 'Padella'),
    'true'::jsonb,
    'load_recent_entries carries the mark'
);

select has_function(
    'public', 'set_entry_favorite', array['uuid', 'boolean'],
    'set_entry_favorite takes an Entry and the mark'
);

reset role;

select is(
    (select e -> 'favorite' from jsonb_array_elements(
        shared_list_preview('19219219-2192-1921-9219-219219219210'::uuid, 'view') -> 'entries') as e
     where e ->> 'name' = 'Padella'),
    'true'::jsonb,
    'a shared List''s preview carries the mark'
);

select * from finish();
rollback;
