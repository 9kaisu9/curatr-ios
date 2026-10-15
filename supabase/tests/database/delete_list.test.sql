-- SQL-level test suite for #112: an owner deletes one of their Lists outright, and everything
-- hanging off it goes with it -- Entries, Fields, Options, values, Photos, grants, grant-links and
-- the Share Link -- while a Watcher keeps a dead tile. Run with `supabase test db`. Fixtures are
-- self-contained, independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 owns the List; 02 holds an edit grant; 03 Watches through the Share Link; 04 is a
-- stranger who is never given anything.
begin;
create extension if not exists pgtap;

select plan(21);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '11211211-2112-1121-1211-211211211201', 'authenticated', 'authenticated', 'owner@delete-list.test'),
    ('00000000-0000-0000-0000-000000000000', '11211211-2112-1121-1211-211211211202', 'authenticated', 'authenticated', 'editor@delete-list.test'),
    ('00000000-0000-0000-0000-000000000000', '11211211-2112-1121-1211-211211211203', 'authenticated', 'authenticated', 'watcher@delete-list.test'),
    ('00000000-0000-0000-0000-000000000000', '11211211-2112-1121-1211-211211211204', 'authenticated', 'authenticated', 'stranger@delete-list.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

set role authenticated;
set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211201","role":"authenticated"}';

select create_list(
    '11211211-2112-1121-1211-211211211210'::uuid, 'Doomed', '', null, 'public', true, false,
    '[{"id":"11211211-2112-1121-1211-211211211250","name":"Cuisine","type":"single_select","is_required":false,"position":0,
       "lower_bound":null,"upper_bound":null,
       "options":[{"id":"11211211-2112-1121-1211-211211211260","name":"Thai","retired":false,"position":0}]}]'::jsonb
);
select create_list('11211211-2112-1121-1211-211211211211'::uuid, 'Survivor', '', null, 'private', true, false, '[]'::jsonb);
select save_entry(
    '11211211-2112-1121-1211-211211211220'::uuid, '11211211-2112-1121-1211-211211211210'::uuid, 'Padella', null,
    '[{"field_id":"11211211-2112-1121-1211-211211211250","field_option_id":"11211211-2112-1121-1211-211211211260"}]'::jsonb,
    '[{"id":"11211211-2112-1121-1211-211211211230","field_id":null,"position":0}]'::jsonb
);
select save_entry('11211211-2112-1121-1211-211211211221'::uuid, '11211211-2112-1121-1211-211211211211'::uuid, 'Kept', null, '[]'::jsonb);

insert into remembered values
    ('edit_link', create_grant_link('11211211-2112-1121-1211-211211211210'::uuid, 'edit')),
    ('stray_link', create_grant_link('11211211-2112-1121-1211-211211211210'::uuid, 'view'));

reset role;
insert into remembered select 'share_token', token from share_link where list_id = '11211211-2112-1121-1211-211211211210';
set role authenticated;

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211202","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'edit_link'));

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211203","role":"authenticated"}';
select watch_share_link((select value from remembered where key = 'share_token'));

-- ---------------------------------------------------------------------------------------------
-- Only the owner may delete, and everyone else gets the same not-found
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211202","role":"authenticated"}';
select throws_ok(
    $$ select delete_list('11211211-2112-1121-1211-211211211210'::uuid) $$,
    'CT002',
    'no List 11211211-2112-1121-1211-211211211210 for this Account',
    'an edit grant-holder cannot delete the List'
);

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211203","role":"authenticated"}';
select throws_ok(
    $$ select delete_list('11211211-2112-1121-1211-211211211210'::uuid) $$,
    'CT002',
    'no List 11211211-2112-1121-1211-211211211210 for this Account',
    'a Watcher cannot delete the List'
);

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211204","role":"authenticated"}';
select throws_ok(
    $$ select delete_list('11211211-2112-1121-1211-211211211210'::uuid) $$,
    'CT002',
    'no List 11211211-2112-1121-1211-211211211210 for this Account',
    'a stranger cannot delete the List'
);

select throws_ok(
    $$ select delete_list('11211211-2112-1121-1211-2112112112ff'::uuid) $$,
    'CT002',
    'no List 11211211-2112-1121-1211-2112112112ff for this Account',
    'a List that does not exist answers the same as one that is not yours'
);

reset role;
select is(
    (select count(*)::int from list where id = '11211211-2112-1121-1211-211211211210'),
    1,
    'a refused delete leaves the List in place'
);

-- A direct delete, past the RPC, is refused by RLS for everyone -- the owner included -- so the
-- RPC is the one way in.
set role authenticated;
set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211201","role":"authenticated"}';
delete from list where id = '11211211-2112-1121-1211-211211211210';
reset role;
select is(
    (select count(*)::int from list where id = '11211211-2112-1121-1211-211211211210'),
    1,
    'a plain delete on the list table removes nothing, even for the owner'
);

-- ---------------------------------------------------------------------------------------------
-- The owner deletes it, and everything hanging off it goes too
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211201","role":"authenticated"}';
select lives_ok(
    $$ select delete_list('11211211-2112-1121-1211-211211211210'::uuid) $$,
    'the owner can delete their List'
);

reset role;
select is((select count(*)::int from list where id = '11211211-2112-1121-1211-211211211210'), 0, 'the List is gone outright, not soft-deleted');
select is((select count(*)::int from entry where list_id = '11211211-2112-1121-1211-211211211210'), 0, 'its Entries are gone');
select is((select count(*)::int from field where list_id = '11211211-2112-1121-1211-211211211210'), 0, 'its Fields are gone');
select is((select count(*)::int from field_option where id = '11211211-2112-1121-1211-211211211260'), 0, 'its Options are gone');
select is((select count(*)::int from field_value where entry_id = '11211211-2112-1121-1211-211211211220'), 0, 'its values are gone');
select is((select count(*)::int from photo where id = '11211211-2112-1121-1211-211211211230'), 0, 'its Photos are gone');
select is(
    (select count(*)::int from photo_purge where photo_id = '11211211-2112-1121-1211-211211211230'),
    1,
    'each of its Photos has a Storage purge recorded (ADR-0006)'
);
select is((select count(*)::int from list_grant where list_id = '11211211-2112-1121-1211-211211211210'), 0, 'its grants are gone');
select is((select count(*)::int from grant_link where list_id = '11211211-2112-1121-1211-211211211210'), 0, 'its grant-links are gone');
select is((select count(*)::int from share_link where list_id = '11211211-2112-1121-1211-211211211210'), 0, 'its Share Link is gone');

select is(
    (select count(*)::int from entry where list_id = '11211211-2112-1121-1211-211211211211'),
    1,
    'the owner''s other Lists are untouched'
);

-- The Share Link page asks `open_share_link`; a deleted List's token answers as any dead one does.
set role anon;
select throws_ok(
    $$ select open_share_link((select value from remembered where key = 'share_token')) $$,
    'CT010',
    'no such link',
    'the deleted List''s Share Link opens nothing, as any dead link does'
);

-- ---------------------------------------------------------------------------------------------
-- Those who reached it keep a dead tile, and dismiss it themselves
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211203","role":"authenticated"}';
select is(
    load_watched_lists(),
    '[{"list_id":"11211211-2112-1121-1211-211211211210","list_name":"Doomed","details":null,"permission":null,"owner":null,"invited":null}]'::jsonb,
    'a Watcher sees the deleted List as a dead tile, still named'
);

set request.jwt.claims to '{"sub":"11211211-2112-1121-1211-211211211202","role":"authenticated"}';
select is(
    load_watched_lists(),
    '[{"list_id":"11211211-2112-1121-1211-211211211210","list_name":"Doomed","details":null,"permission":null,"owner":null,"invited":null}]'::jsonb,
    'an edit grant-holder sees the deleted List as a dead tile, still named'
);

select * from finish();
rollback;
