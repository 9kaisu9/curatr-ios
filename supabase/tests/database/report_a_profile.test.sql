-- SQL-level test suite for #94: a Report on an Account's Profile itself -- its Handle or display
-- name -- with no List or Entry attached, and a Quarantined Account's Profile looking exactly like
-- one with no Public Lists. Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 is the one reported, owning a Public List, and later Quarantined; 02 has no Lists at
-- all, the Profile 01's must come to look like; 03 is a signed-in reporter.
begin;
create extension if not exists pgtap;

select plan(16);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '94949494-9494-9494-9494-949494949401', 'authenticated', 'authenticated', 'reported@profile-report.test'),
    ('00000000-0000-0000-0000-000000000000', '94949494-9494-9494-9494-949494949402', 'authenticated', 'authenticated', 'listless@profile-report.test'),
    ('00000000-0000-0000-0000-000000000000', '94949494-9494-9494-9494-949494949403', 'authenticated', 'authenticated', 'reporter@profile-report.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon, service_role;

set role authenticated;

set request.jwt.claims to '{"sub":"94949494-9494-9494-9494-949494949401","role":"authenticated"}';
select ensure_profile('Offensive Name');
select create_list('94949494-9494-9494-9494-949494949410'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);

set request.jwt.claims to '{"sub":"94949494-9494-9494-9494-949494949402","role":"authenticated"}';
select ensure_profile('Nothing Public');

-- ---------------------------------------------------------------------------------------------
-- Reporting a Profile: anyone, by its Handle, with no List or Entry
-- ---------------------------------------------------------------------------------------------

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select lives_ok(
    $$ insert into remembered values ('anon_report', submit_web_profile_report('offensivename', 'harassment', '  The display name is a slur.  ', '203.0.113.94')) $$,
    'a visitor with no Account can report a Profile'
);
select throws_ok(
    $$ select submit_web_profile_report('nosuchhandle', 'other', 'Probing.', '203.0.113.94') $$,
    'CT010', 'no such link',
    'a Handle no Account holds answers as any dead link does'
);
select throws_ok(
    $$ select submit_web_profile_report('offensivename', 'other', '   ', '203.0.113.94') $$,
    'CT014', 'a Report needs an account of the problem',
    'a Report on a Profile needs an account of the problem too'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select lives_ok(
    $$ select add_report_email((select value from remembered where key = 'anon_report')::uuid, 'visitor@example.com') $$,
    'and leave an email address on it'
);
select throws_ok(
    $$ select * from report $$,
    '42501', null,
    'a visitor cannot read a Report back'
);

set role authenticated;
set request.jwt.claims to '{"sub":"94949494-9494-9494-9494-949494949403","role":"authenticated"}';
select lives_ok(
    $$ insert into remembered values ('signed_in_report', submit_profile_report('OffensiveName', 'other', 'The Handle is an insult.')) $$,
    'a signed-in Account can report a Profile, its Handle in any case'
);
select throws_ok(
    $$ select * from report $$,
    '42501', null,
    'nor can the reporter'
);

set request.jwt.claims to '{"sub":"94949494-9494-9494-9494-949494949401","role":"authenticated"}';
select throws_ok(
    $$ select * from report $$,
    '42501', null,
    'nor the Account it concerns'
);

reset role;
select results_eq(
    $$ select category::text, details, list_id, entry_id, subject_account_id, share_link_token, reporter_account_id, reporter_email
       from report where id = (select value from remembered where key = 'anon_report')::uuid $$,
    $$ values ('harassment', 'The display name is a slur.', null::uuid, null::uuid,
        '94949494-9494-9494-9494-949494949401'::uuid, null::text, null::uuid, 'visitor@example.com') $$,
    'a visitor''s Report records the Profile''s Account and no List, Entry or reporter'
);
select is(
    (select reporter_account_id from report where id = (select value from remembered where key = 'signed_in_report')::uuid),
    '94949494-9494-9494-9494-949494949403'::uuid,
    'a signed-in reporter''s Report records who sent it'
);
select throws_ok(
    $$ insert into report (category, details, entry_id, subject_account_id)
       values ('other', 'An Entry with no List.', gen_random_uuid(), '94949494-9494-9494-9494-949494949401') $$,
    '23514', null,
    'a Report on an Entry still names the List holding it'
);

-- ---------------------------------------------------------------------------------------------
-- Quarantine leaves the Profile reachable, and indistinguishable from one with no Public Lists
-- ---------------------------------------------------------------------------------------------

-- The operator's own call carries no Account.
reset request.jwt.claims;
select quarantine_account('94949494-9494-9494-9494-949494949401', 'harassment',
    (select value from remembered where key = 'anon_report')::uuid);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select lives_ok(
    $$ select load_profile('offensivename') $$,
    'a Quarantined Account''s Profile still resolves'
);
select is(
    load_profile('offensivename') -> 'lists',
    '[]'::jsonb,
    'showing no Public Lists'
);
select is(
    load_profile('offensivename') - 'handle' - 'display_name',
    load_profile('nothingpublic') - 'handle' - 'display_name',
    'and nothing besides its name tells it from an Account that has no Public Lists'
);
select is(
    array(select jsonb_object_keys(load_profile('offensivename')) order by 1),
    array(select jsonb_object_keys(load_profile('nothingpublic')) order by 1),
    'not even which keys it answers with'
);
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select lives_ok(
    $$ select submit_web_profile_report('offensivename', 'other', 'Still offensive.', '203.0.113.94') $$,
    'and it can still be reported, as any other Profile can'
);

select * from finish();
rollback;
