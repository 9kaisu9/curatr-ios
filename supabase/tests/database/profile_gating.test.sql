-- SQL-level test suite for #197's Profile gating, as #193 decided: a Profile is public only while
-- its Account owns a Public List; its Handle is the Account's to pick or change, freely until the
-- Profile is public and once every 30 days after; an old Handle stops resolving at once and is held
-- for its Account for 30 days. Run with `supabase test db`. Fixtures are self-contained,
-- independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 renames, then goes public; 02 competes for Handles and holds an edit grant on 01's
-- Public List; 03 is Quarantined.
begin;
create extension if not exists pgtap;

select plan(36);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '19319319-3193-1931-9319-319319319301', 'authenticated', 'authenticated', 'renamer@profile-gating.test'),
    ('00000000-0000-0000-0000-000000000000', '19319319-3193-1931-9319-319319319302', 'authenticated', 'authenticated', 'rival@profile-gating.test'),
    ('00000000-0000-0000-0000-000000000000', '19319319-3193-1931-9319-319319319303', 'authenticated', 'authenticated', 'quarantined@profile-gating.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

set role authenticated;

-- ---------------------------------------------------------------------------------------------
-- Picking a Handle while the Profile isn't public: free, as often as it likes
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select ensure_profile('Rena Mer');

select is(
    load_own_profile() - 'handle',
    '{"display_name": null, "bio": null, "picture_photo_id": null, "signed_in_name": "Rena Mer", "is_public": false, "renamable_from": null, "handle_prompted": false}'::jsonb,
    'the own Profile: no display name, the sign-in name for the Account alone, not public'
);
select is(suggested_handle(), null, 'with no display name written, no Handle is suggested -- never one from the sign-in name');

select throws_ok($$ select set_handle('ab') $$, 'CT019', 'not a Handle anyone may have', 'too short');
select throws_ok($$ select set_handle('has space') $$, 'CT019', 'not a Handle anyone may have', 'outside [a-z0-9_]');
select throws_ok($$ select set_handle('support') $$, 'CT019', 'not a Handle anyone may have', 'a reserved word');

select is(set_handle('  Rena_1  ') ->> 'handle', 'rena_1', 'a Handle is picked trimmed and in lowercase');
select is(set_handle('rena_2') ->> 'handle', 'rena_2', 'and changed again, freely, while the Profile isn''t public');
select is(load_own_profile() -> 'handle_prompted', 'true'::jsonb, 'picking a Handle counts as having been prompted');

update profile set display_name = 'Rena Mer' where account_id = auth.uid();
select is(suggested_handle(), 'renamer', 'a display name the Account wrote suggests a Handle');

set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319302","role":"authenticated"}';
select ensure_profile(null);
select throws_ok($$ select set_handle('rena_2') $$, 'CT020', 'that Handle is taken', 'another Account''s Handle is taken');
select throws_ok(
    $$ select set_handle('rena_1') $$,
    'CT020', 'that Handle is taken',
    'a Handle let go of is held for its Account, so nobody else can pass for it'
);

set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select is(set_handle('rena_1') ->> 'handle', 'rena_1', 'the Account that let a Handle go may take it back');

reset role;
reset request.jwt.claims;
update released_handle set released_at = now() - interval '30 days 1 minute' where handle = 'rena_2';
set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319302","role":"authenticated"}';
select is(set_handle('rena_2') ->> 'handle', 'rena_2', 'after 30 days a let-go Handle is anyone''s');

-- ---------------------------------------------------------------------------------------------
-- The gate: public only while the Account owns a Public List
-- ---------------------------------------------------------------------------------------------

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select load_profile('rena_1') $$, 'CT010', 'no such link', 'with no Public List, the Profile reads as a dead link');

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select create_list('19319319-3193-1931-9319-319319319310'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select load_profile('rena_1') $$, 'CT010', 'no such link', 'a Private List doesn''t open it');

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select create_list('19319319-3193-1931-9319-319319319311'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
insert into remembered values
    ('edit_link', create_grant_link('19319319-3193-1931-9319-319319319311'::uuid, 'edit'));
select is(load_own_profile() -> 'is_public', 'true'::jsonb, 'the Account sees its Profile is now public');

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select is(load_profile('rena_1') ->> 'handle', 'rena_1', 'owning a Public List opens it');

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319302","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'edit_link'));
set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok(
    $$ select load_profile('rena_2') $$,
    'CT010', 'no such link',
    'an edit grant on someone else''s Public List never makes a Profile public'
);
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select throws_ok(
    $$ select submit_web_profile_report('rena_2', 'other', 'Probing.', '203.0.113.97') $$,
    'CT010', 'no such link',
    'nor can it be reported, which would tell a prober it exists'
);
select lives_ok(
    $$ select submit_web_profile_report('rena_1', 'other', 'Not really.', '203.0.113.97') $$,
    'a public Profile can be reported'
);

-- ---------------------------------------------------------------------------------------------
-- Renaming a public Profile: once every 30 days, and no redirect
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select is(set_handle('rena_public') ->> 'handle', 'rena_public', 'a public Profile may rename');
select is(
    (load_own_profile() ->> 'renamable_from')::timestamptz,
    now() + interval '30 days',
    'and is told when it may next'
);
select throws_ok($$ select set_handle('rena_again') $$, 'CT021', null, 'renaming again within 30 days is refused');
select is(set_handle('RENA_PUBLIC') ->> 'handle', 'rena_public', 'asking for the Handle it already has changes nothing');

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select load_profile('rena_1') $$, 'CT010', 'no such link', 'the old Handle stops resolving at once, with no redirect');
select is(load_profile('rena_public') ->> 'handle', 'rena_public', 'the new one resolves');

reset role;
reset request.jwt.claims;
update profile set public_rename_at = now() - interval '30 days 1 minute'
where account_id = '19319319-3193-1931-9319-319319319301';
set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select is(load_own_profile() -> 'renamable_from', 'null'::jsonb, 'after 30 days it may rename again');

update list set visibility = 'private' where id = '19319319-3193-1931-9319-319319319311';
select is(load_own_profile() -> 'is_public', 'false'::jsonb, 'its last Public List made Private, the Profile isn''t public');
set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select load_profile('rena_public') $$, 'CT010', 'no such link', 'and reads as a dead link again');

-- ---------------------------------------------------------------------------------------------
-- The first-Public prompt, and who may not rename
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319303","role":"authenticated"}';
select ensure_profile('Quinn');
select is(load_own_profile() -> 'handle_prompted', 'false'::jsonb, 'an Account starts unprompted');
select mark_handle_prompted();
select is(load_own_profile() -> 'handle_prompted', 'true'::jsonb, 'skipping the prompt records it, so it isn''t shown again');

reset role;
reset request.jwt.claims;
select quarantine_account('19319319-3193-1931-9319-319319319303', 'harassment');
set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319303","role":"authenticated"}';
select throws_ok($$ select set_handle('escaping') $$, 'CT012', null, 'a Quarantined Account can''t rename to escape a Report');

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select set_handle('anon_pick') $$, '42501', null, 'signed out, there''s no Handle to pick');
select throws_ok($$ select load_own_profile() $$, '42501', null, 'nor own Profile to load');

set role authenticated;
set request.jwt.claims to '{"sub":"19319319-3193-1931-9319-319319319301","role":"authenticated"}';
select throws_ok(
    $$ select handle from released_handle $$,
    '42501', null,
    'no Account reads which Handles are held'
);
select throws_ok(
    $$ update profile set signed_in_name = 'Someone' where account_id = auth.uid() $$,
    '42501', null,
    'nor writes its sign-in name'
);

select * from finish();
rollback;
