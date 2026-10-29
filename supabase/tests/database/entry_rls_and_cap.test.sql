-- SQL-level test suite for #63: RLS on entry/field_value and the entry-cap trigger.
-- Run with `supabase test db`. Exercises Postgres behavior directly, per this ticket's
-- Testing Decision to verify at the SQL level rather than through the Swift client.
begin;
create extension if not exists pgtap;

select plan(14);

-- Fixture accounts/list/field, independent of supabase/seed.sql so this suite is
-- self-contained and safe to run against a freshly migrated (unseeded) database.
insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999902', 'authenticated', 'authenticated', 'other@test.local');

insert into list (name, id, account_id)
values ('List', '99999999-9999-9999-9999-999999999910', '99999999-9999-9999-9999-999999999901');

insert into field (id, list_id, type)
values ('99999999-9999-9999-9999-999999999920', '99999999-9999-9999-9999-999999999910', 'text');

-- The owner can insert an Entry and its Field value.
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select lives_ok(
    $$ insert into entry (id, list_id, name)
       values ('99999999-9999-9999-9999-999999999930', '99999999-9999-9999-9999-999999999910', 'Owner Entry') $$,
    'owner can insert an Entry into their own List'
);

select lives_ok(
    $$ insert into field_value (entry_id, field_id, text_value)
       values ('99999999-9999-9999-9999-999999999930', '99999999-9999-9999-9999-999999999920', 'hello') $$,
    'owner can insert a field_value on their own Entry'
);

select is(
    (select count(*)::int from entry where id = '99999999-9999-9999-9999-999999999930'),
    1,
    'owner can see their own Entry'
);

reset role;

-- A different account cannot write into, or even see, that Entry/field_value.
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999902","role":"authenticated"}';

select throws_ok(
    $$ insert into entry (id, list_id, name)
       values ('99999999-9999-9999-9999-999999999931', '99999999-9999-9999-9999-999999999910', 'Intruder Entry') $$,
    '42501',
    null,
    'a different account cannot insert an Entry into someone else''s List'
);

select is(
    (select count(*)::int from entry where id = '99999999-9999-9999-9999-999999999930'),
    0,
    'a different account cannot see the owner''s Entry'
);

select throws_ok(
    $$ insert into field_value (entry_id, field_id, text_value)
       values ('99999999-9999-9999-9999-999999999930', '99999999-9999-9999-9999-999999999920', 'intrusion') $$,
    '42501',
    null,
    'a different account cannot insert a field_value on someone else''s Entry'
);

reset role;

-- UPDATE: the owner can change their own Entry and field_value; a different account's
-- update matches no rows at all (RLS filters via USING, so this isn't an error -- it's a
-- no-op), and never changes the data.
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select lives_ok(
    $$ update entry set name = 'Owner Entry (edited)' where id = '99999999-9999-9999-9999-999999999930' $$,
    'owner can update their own Entry'
);

select is(
    (select name from entry where id = '99999999-9999-9999-9999-999999999930'),
    'Owner Entry (edited)',
    'the owner''s update actually took effect'
);

select lives_ok(
    $$ update field_value set text_value = 'updated value'
       where entry_id = '99999999-9999-9999-9999-999999999930'
         and field_id = '99999999-9999-9999-9999-999999999920' $$,
    'owner can update a field_value on their own Entry'
);

reset role;

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999902","role":"authenticated"}';

select is_empty(
    $$ update entry set name = 'Hacked' where id = '99999999-9999-9999-9999-999999999930' returning 1 $$,
    'a different account''s update matches no rows on someone else''s Entry'
);

select is_empty(
    $$ update field_value set text_value = 'hacked'
       where entry_id = '99999999-9999-9999-9999-999999999930'
         and field_id = '99999999-9999-9999-9999-999999999920'
       returning 1 $$,
    'a different account''s update matches no rows on someone else''s field_value'
);

reset role;

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select is(
    (select name from entry where id = '99999999-9999-9999-9999-999999999930'),
    'Owner Entry (edited)',
    'the intruder''s update did not change the Entry'
);

reset role;

-- The entry-cap trigger, exercised at cap = 1 (the fixture List already holds one Entry).
update app_config set entry_cap = 1;

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select throws_ok(
    $$ insert into entry (id, list_id, name)
       values ('99999999-9999-9999-9999-999999999932', '99999999-9999-9999-9999-999999999910', 'Over Cap') $$,
    'CT001',
    'entry_cap_reached',
    'inserting past the Entry cap is rejected'
);

reset role;

-- Soft-deleting the existing Entry frees the cap back up.
update entry set deleted_at = now() where id = '99999999-9999-9999-9999-999999999930';

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select lives_ok(
    $$ insert into entry (id, list_id, name)
       values ('99999999-9999-9999-9999-999999999933', '99999999-9999-9999-9999-999999999910', 'Fits After Delete') $$,
    'a soft-deleted Entry no longer counts against the cap'
);

reset role;

select * from finish();
rollback;
