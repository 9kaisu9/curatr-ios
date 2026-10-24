-- SQL-level test suite for #88: named grants claimed through a grant-link, Watch, and the access
-- they give (CONTEXT.md's Sharing, Permission and Watch; ADR-0003/0004). Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per #63's
-- precedent.
--
-- Accounts: 01 owns both Lists; 02 is invited to view, 03 to edit; 04 is a stranger who is never
-- given anything; 05 Watches the Public List through its Share Link.
begin;
create extension if not exists pgtap;

select plan(81);

insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data)
values
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888801', 'authenticated', 'authenticated', 'owner@sharing.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888802', 'authenticated', 'authenticated', 'viewer@sharing.test', '{"full_name":"Vera Viewer"}'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888803', 'authenticated', 'authenticated', 'editor@sharing.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888804', 'authenticated', 'authenticated', 'stranger@sharing.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888805', 'authenticated', 'authenticated', 'watcher@sharing.test', '{"name":"Wes Watcher"}');

-- Tokens and results the tests hand between roles. Temp tables, since a psql variable can't be
-- set from a query result inside pgTAP's single transaction.
create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

set role authenticated;
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

select create_list('88888888-8888-8888-8888-888888888810'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select create_list('88888888-8888-8888-8888-888888888811'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
select save_entry('88888888-8888-8888-8888-888888888820'::uuid, '88888888-8888-8888-8888-888888888810'::uuid, 'Seeded', null, '[]'::jsonb,
    '[{"id":"88888888-8888-8888-8888-888888888830","field_id":null,"position":0}]'::jsonb);
select save_entry('88888888-8888-8888-8888-888888888821'::uuid, '88888888-8888-8888-8888-888888888811'::uuid, 'Public Entry', null, '[]'::jsonb);

-- ---------------------------------------------------------------------------------------------
-- Generating a grant-link is the owner's alone
-- ---------------------------------------------------------------------------------------------

insert into remembered values
    ('view_link', create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'view')),
    ('edit_link', create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'edit')),
    ('stray_link', create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'view'));

select matches(
    (select value from remembered where key = 'view_link'),
    '^[A-Za-z0-9_-]{32}$',
    'a grant-link token is 32 URL-safe characters (192 random bits)'
);

select isnt(
    (select value from remembered where key = 'view_link'),
    (select value from remembered where key = 'edit_link'),
    'every grant-link gets its own token'
);

reset role;
select is(
    (select expires_at::date from grant_link where token = (select value from remembered where key = 'view_link')),
    (now() + interval '7 days')::date,
    'a grant-link expires seven days after it is generated'
);
set role authenticated;

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888804","role":"authenticated"}';

select throws_ok(
    $$ select create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'view') $$,
    'CT002',
    null,
    'another Account cannot generate a grant-link on a List it does not own'
);

select throws_ok(
    $$ select 1 from grant_link $$,
    '42501',
    null,
    'grant-links cannot be read through PostgREST at all'
);

select throws_ok(
    $$ insert into list_grant (list_id, account_id, permission)
       values ('88888888-8888-8888-8888-888888888810', '88888888-8888-8888-8888-888888888804', 'edit') $$,
    '42501',
    null,
    'a grant cannot be written directly -- only claimed'
);

-- ---------------------------------------------------------------------------------------------
-- Before claiming, an invitee can see nothing
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888810' $$,
    'a List is invisible to an Account holding no grant on it'
);

select is(
    load_entries('88888888-8888-8888-8888-888888888810'::uuid),
    '[]'::jsonb,
    'its Entries are invisible too'
);

-- ---------------------------------------------------------------------------------------------
-- Opening a grant-link is anonymous and leaves no record
-- ---------------------------------------------------------------------------------------------

reset role;
set role anon;
set request.jwt.claims to '{"role":"anon"}';

select is(
    (select open_grant_link((select value from remembered where key = 'view_link')) -> 'details' ->> 'name'),
    'Private one',
    'opening a grant-link without signing in shows its List'
);

select is(
    (select jsonb_array_length(open_grant_link((select value from remembered where key = 'view_link')) -> 'entries')),
    1,
    'and its Entries'
);

select is(
    (select open_grant_link((select value from remembered where key = 'edit_link')) ->> 'permission'),
    'edit',
    'and which Permission it would grant'
);

select throws_ok(
    $$ select open_grant_link('not-a-real-token') $$,
    'CT010',
    null,
    'a token that matches no grant-link opens nothing'
);

select throws_ok(
    $$ select claim_grant_link((select value from remembered where key = 'view_link')) $$,
    '42501',
    null,
    'claiming a grant-link requires signing in'
);

select throws_ok(
    $$ select 1 from list_grant $$,
    '42501',
    null,
    'an anonymous caller cannot read grants at all'
);

reset role;

select ok(
    (select claimed_at is null from grant_link where token = (select value from remembered where key = 'view_link')),
    'opening a grant-link does not use it up'
);

select is_empty(
    $$ select 1 from list_grant where list_id = '88888888-8888-8888-8888-888888888810' $$,
    'and grants nothing'
);

-- ---------------------------------------------------------------------------------------------
-- Claiming
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is(
    claim_grant_link((select value from remembered where key = 'view_link')),
    '88888888-8888-8888-8888-888888888810'::uuid,
    'claiming a grant-link returns its List'
);

select is(
    (select permission::text from list_grant
     where list_id = '88888888-8888-8888-8888-888888888810' and account_id = '88888888-8888-8888-8888-888888888802'),
    'view',
    'claiming a view grant-link grants view'
);

select is(
    (select count(*)::int from watch where list_id = '88888888-8888-8888-8888-888888888810'),
    1,
    'and Watches the List, so it appears alongside the Account''s own'
);

select is(
    claim_grant_link((select value from remembered where key = 'view_link')),
    '88888888-8888-8888-8888-888888888810'::uuid,
    'claiming the same link again, as a retry would, succeeds again'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888804","role":"authenticated"}';

select throws_ok(
    $$ select claim_grant_link((select value from remembered where key = 'view_link')) $$,
    'CT010',
    null,
    'a grant-link is single-use: another Account cannot claim it after it has been claimed'
);

select throws_ok(
    $$ select open_grant_link((select value from remembered where key = 'view_link')) $$,
    'CT010',
    null,
    'nor open it'
);

reset role;
update grant_link set expires_at = now() - interval '1 minute'
where token = (select value from remembered where key = 'stray_link');
set role authenticated;

select throws_ok(
    $$ select claim_grant_link((select value from remembered where key = 'stray_link')) $$,
    'CT010',
    null,
    'an expired grant-link cannot be claimed'
);

select throws_ok(
    $$ select open_grant_link((select value from remembered where key = 'stray_link')) $$,
    'CT010',
    null,
    'nor opened'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

insert into remembered values ('owner_link', create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'edit'));

select is(
    claim_grant_link((select value from remembered where key = 'owner_link')),
    '88888888-8888-8888-8888-888888888810'::uuid,
    'the owner opening their own grant-link just reaches their List'
);

reset role;
select ok(
    (select claimed_at is null from grant_link where token = (select value from remembered where key = 'owner_link')),
    'without using the link up for the invitee it was meant for'
);
select is_empty(
    $$ select 1 from list_grant where account_id = '88888888-8888-8888-8888-888888888801' $$,
    'or granting the owner anything'
);
set role authenticated;

-- ---------------------------------------------------------------------------------------------
-- A view grant reads, and only reads
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is(
    (select name from list where id = '88888888-8888-8888-8888-888888888810'),
    'Private one',
    'a view grant-holder can read the List'
);

select is(
    jsonb_array_length(load_entries('88888888-8888-8888-8888-888888888810'::uuid)),
    1,
    'and its Entries'
);

select lives_ok(
    $$ select load_schema('88888888-8888-8888-8888-888888888810'::uuid) $$,
    'and its Schema'
);

select ok(
    can_view_photo('88888888-8888-8888-8888-888888888830'),
    'and its Photos'
);

select ok(
    not can_write_photo('88888888-8888-8888-8888-888888888830'),
    'but cannot upload a Photo''s bytes'
);

select throws_ok(
    $$ select save_entry('88888888-8888-8888-8888-888888888822'::uuid, '88888888-8888-8888-8888-888888888810'::uuid, 'Nope', null, '[]'::jsonb) $$,
    '42501',
    null,
    'nor add an Entry'
);

select throws_ok(
    $$ select update_entry('88888888-8888-8888-8888-888888888820'::uuid, 'Renamed', null, '{}'::uuid[], '[]'::jsonb) $$,
    'CT005',
    null,
    'nor edit one'
);

select throws_ok(
    $$ select delete_entry('88888888-8888-8888-8888-888888888820'::uuid) $$,
    'CT005',
    null,
    'nor delete one'
);

-- ---------------------------------------------------------------------------------------------
-- An edit grant writes Entries, and still nothing else
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888803","role":"authenticated"}';

select is(
    claim_grant_link((select value from remembered where key = 'edit_link')),
    '88888888-8888-8888-8888-888888888810'::uuid,
    'an edit grant-link claims like a view one'
);

select lives_ok(
    $$ select save_entry('88888888-8888-8888-8888-888888888823'::uuid, '88888888-8888-8888-8888-888888888810'::uuid, 'By editor', null, '[]'::jsonb,
           '[{"id":"88888888-8888-8888-8888-888888888831","field_id":null,"position":0}]'::jsonb) $$,
    'an edit grant-holder can add an Entry, Photos and all'
);

select ok(
    can_write_photo('88888888-8888-8888-8888-888888888831'),
    'and upload its Photo''s bytes'
);

select lives_ok(
    $$ select update_entry('88888888-8888-8888-8888-888888888820'::uuid, 'Edited', null, '{}'::uuid[], '[]'::jsonb) $$,
    'and edit an Entry the owner added'
);

select lives_ok(
    $$ select delete_entry('88888888-8888-8888-8888-888888888823'::uuid) $$,
    'and delete one'
);

select throws_ok(
    $$ select save_schema('88888888-8888-8888-8888-888888888810'::uuid, false, false, '[]'::jsonb) $$,
    'CT002',
    null,
    'but cannot change the Schema'
);

select is_empty(
    $$ update list set visibility = 'public' where id = '88888888-8888-8888-8888-888888888810' returning id $$,
    'nor the Visibility -- onward-sharing stays the owner''s'
);

select throws_ok(
    $$ select create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'view') $$,
    'CT002',
    null,
    'nor generate a grant-link of their own'
);

select throws_ok(
    $$ select load_membership('88888888-8888-8888-8888-888888888810'::uuid) $$,
    'CT002',
    null,
    'nor see who else holds a grant'
);

select throws_ok(
    $$ select revoke_grant('88888888-8888-8888-8888-888888888810'::uuid, '88888888-8888-8888-8888-888888888802'::uuid) $$,
    'CT002',
    null,
    'nor revoke one'
);

select is(
    (select count(*)::int from list_grant),
    1,
    'a grant-holder sees their own grant, not anyone else''s'
);

-- ---------------------------------------------------------------------------------------------
-- The membership list
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

select is(
    (select jsonb_agg(jsonb_build_array(g ->> 'name', g ->> 'permission') order by g ->> 'permission' desc)
     from jsonb_array_elements(load_membership('88888888-8888-8888-8888-888888888810'::uuid) -> 'grants') g),
    '[["Curatr user", "view"], ["Curatr user", "edit"]]'::jsonb,
    'the owner sees every grant-holder, view apart from edit -- never by the email, nor by a name sign-in gave that it never wrote itself (#193)'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888804","role":"authenticated"}';

select throws_ok(
    $$ select load_membership('88888888-8888-8888-8888-888888888810'::uuid) $$,
    'CT002',
    null,
    'another Account cannot see a List''s membership'
);

select throws_ok(
    $$ select revoke_grant('88888888-8888-8888-8888-888888888810'::uuid, '88888888-8888-8888-8888-888888888802'::uuid) $$,
    'CT002',
    null,
    'nor revoke a grant on it'
);

-- ---------------------------------------------------------------------------------------------
-- Watched Lists, and the dead tile
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is(
    (select jsonb_build_array(w -> 'details' ->> 'name', w ->> 'permission')
     from jsonb_array_elements(load_watched_lists()) w),
    '["Private one", "view"]'::jsonb,
    'a grant-holder''s Watched Lists include the List, with their Permission'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

update list set name = 'Private one, renamed' where id = '88888888-8888-8888-8888-888888888810';

select lives_ok(
    $$ select revoke_grant('88888888-8888-8888-8888-888888888810'::uuid, '88888888-8888-8888-8888-888888888802'::uuid) $$,
    'the owner can revoke one grant'
);

select is(
    (select jsonb_agg(g ->> 'name')
     from jsonb_array_elements(load_membership('88888888-8888-8888-8888-888888888810'::uuid) -> 'grants') g),
    '["Curatr user"]'::jsonb,
    'without touching anyone else''s'
);

select lives_ok(
    $$ select revoke_grant('88888888-8888-8888-8888-888888888810'::uuid, '88888888-8888-8888-8888-888888888802'::uuid) $$,
    'revoking a grant already revoked, as a retry would, succeeds again'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888810' $$,
    'a revoked grant-holder loses the List'
);

select ok(
    not can_view_photo('88888888-8888-8888-8888-888888888830'),
    'and its Photos, at the same moment'
);

select throws_ok(
    $$ select open_grant_link((select value from remembered where key = 'view_link')) $$,
    'CT010',
    null,
    'and the link they claimed no longer opens it'
);

select is(
    load_watched_lists(),
    '[{"list_id": "88888888-8888-8888-8888-888888888810", "list_name": "Private one, renamed", "details": null, "permission": null, "owner": null, "invited": null}]'::jsonb,
    'and it stays among their Watched Lists as a dead tile, under the name it last had'
);

select is_empty(
    $$ delete from watch where account_id = '88888888-8888-8888-8888-888888888803' returning 1 $$,
    'an Account cannot dismiss someone else''s Watch'
);

select isnt_empty(
    $$ delete from watch where list_id = '88888888-8888-8888-8888-888888888810' returning 1 $$,
    'a dead tile is dismissed by its watcher'
);

select is(load_watched_lists(), '[]'::jsonb, 'and is gone once dismissed');

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
update list set name = 'Private one, renamed again' where id = '88888888-8888-8888-8888-888888888810';
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888803","role":"authenticated"}';

select is(
    (select list_name from watch where list_id = '88888888-8888-8888-8888-888888888810'),
    'Private one, renamed again',
    'a Watch that can still read its List follows its renames'
);

delete from watch where list_id = '88888888-8888-8888-8888-888888888810';
select claim_grant_link((select value from remembered where key = 'edit_link'));

select is(
    (select count(*)::int from watch where list_id = '88888888-8888-8888-8888-888888888810'),
    1,
    'following an already-claimed link again puts back a Watch dismissed meanwhile'
);

-- ---------------------------------------------------------------------------------------------
-- Watching a Public List through its Share Link
-- ---------------------------------------------------------------------------------------------

reset role;
insert into remembered
select 'share_link', token from share_link where list_id = '88888888-8888-8888-8888-888888888811';
set role authenticated;

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888805","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888811' $$,
    'a Public List is not readable by id alone -- reaching it takes its Share Link'
);

select is(
    (select open_share_link((select value from remembered where key = 'share_link')) -> 'details' ->> 'name'),
    'Public one',
    'opening a Share Link in the app shows its List'
);

select throws_ok(
    $$ select open_share_link('not-a-real-token') $$,
    'CT010',
    null,
    'a token that matches no Share Link opens nothing'
);

select is(
    watch_share_link((select value from remembered where key = 'share_link')),
    '88888888-8888-8888-8888-888888888811'::uuid,
    'anyone signed in can Watch a Public List from its Share Link'
);

select is(
    jsonb_array_length(load_entries('88888888-8888-8888-8888-888888888811'::uuid)),
    1,
    'and then reads it like any viewer'
);

select is_empty(
    $$ select 1 from list_grant where account_id = '88888888-8888-8888-8888-888888888805' $$,
    'Watching a Public List needs no grant'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

select is(
    (select jsonb_agg(w ->> 'name') from jsonb_array_elements(load_membership('88888888-8888-8888-8888-888888888811'::uuid) -> 'watchers') w),
    '["Curatr user"]'::jsonb,
    'the owner sees who Watches a Public List -- not by a name sign-in gave (#193)'
);

select is(
    watch_share_link((select value from remembered where key = 'share_link')),
    '88888888-8888-8888-8888-888888888811'::uuid,
    'the owner following their own Share Link just reaches their List'
);

select is(
    (select count(*)::int from watch where account_id = '88888888-8888-8888-8888-888888888801'),
    0,
    'without Watching it'
);

select regenerate_share_link('88888888-8888-8888-8888-888888888811'::uuid);

select is(
    load_membership('88888888-8888-8888-8888-888888888811'::uuid) -> 'watchers',
    '[]'::jsonb,
    'regenerating the Share Link drops every Watcher it reached'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888805","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888811' $$,
    'a Watcher of a regenerated Share Link loses the List'
);

select is(
    (select details from jsonb_to_recordset(load_watched_lists()) as w(details jsonb)),
    null,
    'and sees it as a dead tile'
);

select throws_ok(
    $$ select watch_share_link((select value from remembered where key = 'share_link')) $$,
    'CT010',
    null,
    'and cannot Watch again with the old link'
);

reset role;
update remembered set value = (select token from share_link where list_id = '88888888-8888-8888-8888-888888888811')
where key = 'share_link';
set role authenticated;

select watch_share_link((select value from remembered where key = 'share_link'));

select isnt_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888811' $$,
    'Watching through the new link reaches the List again'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
update list set visibility = 'private' where id = '88888888-8888-8888-8888-888888888811';
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888805","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888811' $$,
    'setting a Public List Private ends a Share Link Watcher''s access'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
update list set name = 'Public one, renamed' where id = '88888888-8888-8888-8888-888888888811';
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888805","role":"authenticated"}';

select is(
    (select list_name from watch where list_id = '88888888-8888-8888-8888-888888888811'),
    'Public one',
    'a dead tile keeps the name it last had -- renames after access ended never reach it'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
update list set visibility = 'public' where id = '88888888-8888-8888-8888-888888888811';
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888805","role":"authenticated"}';

select is_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888811' $$,
    'and going Public again does not bring it back -- the new Share Link is a new link'
);

-- ---------------------------------------------------------------------------------------------
-- A grant survives Visibility; a Share Link Watcher who is also granted keeps the grant's access
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
update list set visibility = 'public' where id = '88888888-8888-8888-8888-888888888810';
update list set visibility = 'private' where id = '88888888-8888-8888-8888-888888888810';
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888803","role":"authenticated"}';

select isnt_empty(
    $$ select 1 from list where id = '88888888-8888-8888-8888-888888888810' $$,
    'a named grant is unaffected by the List going Public and back to Private'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';
insert into remembered values ('upgrade_link', create_grant_link('88888888-8888-8888-8888-888888888810'::uuid, 'view'));
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888803","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'upgrade_link'));

select is(
    (select permission::text from list_grant where account_id = '88888888-8888-8888-8888-888888888803'),
    'edit',
    'claiming a view grant-link never downgrades an edit grant already held'
);

select * from finish();
rollback;
