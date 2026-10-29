-- SQL-level test suite for load_recent_entries: home's Recent Entries across every List an Account
-- owns. Run with `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql.
begin;
create extension if not exists pgtap;

select plan(6);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '77777777-7777-7777-7777-777777777701', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '77777777-7777-7777-7777-777777777702', 'authenticated', 'authenticated', 'other@test.local');

insert into list (name, id, account_id)
values
    ('List', '77777777-7777-7777-7777-777777777710', '77777777-7777-7777-7777-777777777701'),
    ('List', '77777777-7777-7777-7777-777777777711', '77777777-7777-7777-7777-777777777701'),
    ('List', '77777777-7777-7777-7777-777777777712', '77777777-7777-7777-7777-777777777702');

insert into field (id, list_id, type)
values ('77777777-7777-7777-7777-777777777720', '77777777-7777-7777-7777-777777777710', 'text');

-- Oldest is created first but edited last, so it is the most recent activity.
insert into entry (id, list_id, name, created_at, updated_at, deleted_at)
values
    ('77777777-7777-7777-7777-777777777730', '77777777-7777-7777-7777-777777777710', 'Oldest, edited today', now() - interval '3 days', now(), null),
    ('77777777-7777-7777-7777-777777777731', '77777777-7777-7777-7777-777777777711', 'Yesterday', now() - interval '1 day', now() - interval '1 day', null),
    ('77777777-7777-7777-7777-777777777732', '77777777-7777-7777-7777-777777777710', 'Two days ago', now() - interval '2 days', now() - interval '2 days', null),
    ('77777777-7777-7777-7777-777777777733', '77777777-7777-7777-7777-777777777710', 'Deleted', now(), now(), now()),
    ('77777777-7777-7777-7777-777777777734', '77777777-7777-7777-7777-777777777712', 'Someone else''s', now(), now(), null);

insert into field_value (entry_id, field_id, text_value)
values ('77777777-7777-7777-7777-777777777730', '77777777-7777-7777-7777-777777777720', 'hello');

set role authenticated;
set request.jwt.claims to '{"sub":"77777777-7777-7777-7777-777777777701","role":"authenticated"}';

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(load_recent_entries(10)) as r),
    '["Oldest, edited today", "Yesterday", "Two days ago"]'::jsonb,
    'load_recent_entries returns the Account''s live Entries across its Lists, most recently changed first'
);

select is(
    (select jsonb_agg(r ->> 'list_id') from jsonb_array_elements(load_recent_entries(10)) as r),
    '["77777777-7777-7777-7777-777777777710", "77777777-7777-7777-7777-777777777711", "77777777-7777-7777-7777-777777777710"]'::jsonb,
    'each recent Entry says which List it is in'
);

select is(
    (select r -> 'entry' -> 'values' -> 0 ->> 'text_value' from jsonb_array_elements(load_recent_entries(10)) as r
     where r -> 'entry' ->> 'name' = 'Oldest, edited today'),
    'hello',
    'a recent Entry carries its values, in the same shape load_entries uses'
);

select is(
    jsonb_array_length(load_recent_entries(2)),
    2,
    'load_recent_entries returns at most the limit'
);

select is(
    (select jsonb_agg(e ->> 'name') from jsonb_array_elements(
        load_entries('77777777-7777-7777-7777-777777777710'::uuid)) as e),
    '["Two days ago", "Oldest, edited today"]'::jsonb,
    'load_entries still orders by creation, not by last change'
);

set request.jwt.claims to '{"sub":"77777777-7777-7777-7777-777777777702","role":"authenticated"}';

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(load_recent_entries(10)) as r),
    '["Someone else''s"]'::jsonb,
    'another Account sees only its own recent Entries'
);

select * from finish();
rollback;
