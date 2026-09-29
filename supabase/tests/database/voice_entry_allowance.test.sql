-- SQL-level test suite for #67: app_config.voice_entry_trial_grant and the voice_entry_usage
-- ledger stay locked to service_role, exactly like entry_cap and app_config itself (see
-- entry_rls_and_cap.test.sql) -- no authenticated Account reads or writes either directly, since
-- only the extraction Edge Function (holding the service-role key) ever touches them.
-- Run with `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql.
begin;
create extension if not exists pgtap;

select plan(6);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@test.local');

select is(
    (select voice_entry_trial_grant from app_config),
    20,
    'the Trial Grant default is 20, per #7'
);

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

-- RLS enabled with no SELECT policy filters reads to nothing rather than raising -- same
-- behavior entry_rls_and_cap.test.sql exercises for cross-account reads via is_empty.
select is_empty(
    $$ select 1 from voice_entry_usage $$,
    'an authenticated Account reads no rows from the usage ledger (no SELECT policy exists)'
);

select throws_ok(
    $$ insert into voice_entry_usage (account_id) values ('99999999-9999-9999-9999-999999999901') $$,
    '42501',
    null,
    'an authenticated Account cannot write the usage ledger directly'
);

select is_empty(
    $$ select 1 from app_config $$,
    'an authenticated Account reads no rows from app_config directly (unchanged by this migration)'
);

reset role;

-- service_role (what the Edge Function actually uses) bypasses RLS entirely and can record usage.
set role service_role;

select lives_ok(
    $$ insert into voice_entry_usage (account_id) values ('99999999-9999-9999-9999-999999999901') $$,
    'service_role can record a Voice Entry usage row'
);

select is(
    (select count(*)::int from voice_entry_usage where account_id = '99999999-9999-9999-9999-999999999901'),
    1,
    'the recorded usage row is readable back by service_role'
);

reset role;

select * from finish();
rollback;
