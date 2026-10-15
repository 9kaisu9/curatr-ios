-- SQL-level test suite for leaving a List and stopping Watching one: `leave_list` gives up the
-- caller's named grant along with their Watch, and `load_watched_lists` says which Watched Lists
-- came through a grant, so the app can offer Leave List for those and Stop Watching for the rest.
-- Run with `supabase test db`. Fixtures are self-contained.
--
-- Accounts: 01 owns both Lists; 02 holds an edit grant on the Private one; 03 holds a view grant on
-- it too; 04 Watches the Public one through its Share Link.
begin;
create extension if not exists pgtap;

select plan(14);

insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data)
values
    ('00000000-0000-0000-0000-000000000000', '7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c01', 'authenticated', 'authenticated', 'owner@leave.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c02', 'authenticated', 'authenticated', 'editor@leave.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c03', 'authenticated', 'authenticated', 'viewer@leave.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c04', 'authenticated', 'authenticated', 'watcher@leave.test', '{}');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated;

set role authenticated;
set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c01","role":"authenticated"}';
select create_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select create_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c11'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
insert into remembered values
    ('edit_link', create_grant_link('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'::uuid, 'edit')),
    ('view_link', create_grant_link('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'::uuid, 'view'));
reset role;
insert into remembered select 'share_token', token from share_link where list_id = '7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c11';
set role authenticated;

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c02","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'edit_link'));
set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c03","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'view_link'));
set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c04","role":"authenticated"}';
select watch_share_link((select value from remembered where key = 'share_token'));

-- ---------------------------------------------------------------------------------------------
-- Which Watched Lists came through a grant
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c02","role":"authenticated"}';
select is(
    load_watched_lists() -> 0 -> 'invited',
    'true'::jsonb,
    'a List Watched by claiming a grant-link says it came through a grant'
);

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c04","role":"authenticated"}';
select is(
    load_watched_lists() -> 0 -> 'invited',
    'false'::jsonb,
    'a List Watched through its Share Link says it didn''t'
);

-- ---------------------------------------------------------------------------------------------
-- Leaving a List reached through a grant
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c02","role":"authenticated"}';
select lives_ok(
    $$ select leave_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10') $$,
    'an edit grant-holder leaves the List'
);

select is(load_watched_lists(), '[]'::jsonb, 'it is gone from their Watched Lists, with no dead tile left behind');
select ok(not can_view_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'), 'and they can no longer see it');
select ok(not can_edit_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'), 'nor change it');

select throws_ok(
    $$ select claim_grant_link((select value from remembered where key = 'edit_link')) $$,
    'CT010',
    null,
    'the link they claimed doesn''t bring them back: coming back takes a new invite'
);

select lives_ok(
    $$ select leave_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10') $$,
    'leaving again succeeds, so a retried leave doesn''t report a failure'
);

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c01","role":"authenticated"}';
select is(
    jsonb_array_length(load_membership('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10') -> 'grants'),
    1,
    'the owner''s People list loses them, and keeps everyone else'
);

select lives_ok(
    $$ select leave_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10') $$,
    'the owner leaving their own List changes nothing'
);

select ok(can_edit_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c10'), '... they still own it');

-- ---------------------------------------------------------------------------------------------
-- Stopping Watching through a Share Link
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c04","role":"authenticated"}';
select lives_ok(
    $$ select leave_list('7c7c7c7c-7c7c-7c7c-7c7c-7c7c7c7c7c11') $$,
    'a Share Link Watcher stops Watching'
);

select is(load_watched_lists(), '[]'::jsonb, 'it is gone from their Watched Lists');

-- ---------------------------------------------------------------------------------------------
-- Who may ask
-- ---------------------------------------------------------------------------------------------

reset role;
select ok(
    not has_function_privilege('anon', 'leave_list(uuid)', 'execute')
        and has_function_privilege('authenticated', 'leave_list(uuid)', 'execute'),
    'leaving needs an Account'
);

select * from finish();
rollback;
