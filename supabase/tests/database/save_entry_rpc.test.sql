-- SQL-level test suite for #65's save_entry RPC: the one-transaction entry + field_value write,
-- retry-safety, and that it inherits entry-cap/RLS rather than re-implementing either. Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per #63's
-- precedent.
begin;
create extension if not exists pgtap;

select plan(10);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999902', 'authenticated', 'authenticated', 'other@test.local');

insert into list (name, id, account_id)
values ('List', '99999999-9999-9999-9999-999999999910', '99999999-9999-9999-9999-999999999901');

insert into field (id, list_id, type)
values
    ('99999999-9999-9999-9999-999999999920', '99999999-9999-9999-9999-999999999910', 'text'),
    ('99999999-9999-9999-9999-999999999921', '99999999-9999-9999-9999-999999999910', 'multi_select');

insert into field_option (id, field_id)
values
    ('99999999-9999-9999-9999-999999999940', '99999999-9999-9999-9999-999999999921'),
    ('99999999-9999-9999-9999-999999999941', '99999999-9999-9999-9999-999999999921');

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select lives_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999930'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Owner Entry',
        8.5,
        '[
            {"field_id": "99999999-9999-9999-9999-999999999920", "text_value": "hello"},
            {"field_id": "99999999-9999-9999-9999-999999999921", "field_option_id": "99999999-9999-9999-9999-999999999940"},
            {"field_id": "99999999-9999-9999-9999-999999999921", "field_option_id": "99999999-9999-9999-9999-999999999941"}
        ]'::jsonb
    ) $$,
    'the owner can call save_entry for their own List'
);

select is(
    (select name from entry where id = '99999999-9999-9999-9999-999999999930'),
    'Owner Entry',
    'save_entry wrote the entry row'
);

select is(
    (select count(*)::int from field_value where entry_id = '99999999-9999-9999-9999-999999999930'),
    3,
    'save_entry wrote one field_value row per single-valued Field and one per selected Multi-Select Option'
);

-- Retry with the same client-generated id and different field values: a no-op, not a second
-- write -- the original transaction already committed both the Entry and its field_values
-- together, so nothing about the retried payload should be re-applied.
select lives_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999930'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Changed Name',
        1.0,
        '[]'::jsonb
    ) $$,
    'retrying save_entry with the same id does not error'
);

select is(
    (select name from entry where id = '99999999-9999-9999-9999-999999999930'),
    'Owner Entry',
    'a retry left the original entry row untouched'
);

select is(
    (select count(*)::int from field_value where entry_id = '99999999-9999-9999-9999-999999999930'),
    3,
    'a retry did not duplicate or drop field_value rows'
);

reset role;

-- A different account cannot use save_entry to write into someone else's List: RLS rejects the
-- underlying entry insert exactly as it would a direct insert, since save_entry runs invoker-side.
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999902","role":"authenticated"}';

select throws_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999931'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Intruder Entry',
        null,
        '[]'::jsonb
    ) $$,
    '42501',
    null,
    'a different account cannot save_entry into someone else''s List'
);

reset role;

-- The entry-cap trigger still fires through save_entry, unchanged.
update app_config set entry_cap = 1;

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select throws_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999932'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Over Cap',
        null,
        '[]'::jsonb
    ) $$,
    'CT001',
    'entry_cap_reached',
    'save_entry surfaces the entry-cap rejection unchanged'
);

select is(
    (select count(*)::int from entry where list_id = '99999999-9999-9999-9999-999999999910'),
    1,
    'the over-cap attempt left no partial entry row behind'
);

-- Retrying the Entry that's already sitting exactly at the cap must stay a safe no-op, not
-- spuriously trip entry_cap_reached -- the regression `save_entry`'s `exists` short-circuit
-- guards against: a bare `on conflict (id) do nothing` still runs the BEFORE INSERT cap trigger
-- for the doomed-to-be-skipped row.
select lives_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999930'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Owner Entry',
        1.0,
        '[]'::jsonb
    ) $$,
    'retrying an already-saved Entry sitting at the cap does not spuriously trip entry_cap_reached'
);

reset role;

select * from finish();
rollback;
