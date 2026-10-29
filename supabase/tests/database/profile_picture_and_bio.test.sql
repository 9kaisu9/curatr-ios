-- SQL-level test suite for #91's editable Profile: display name, bio and profile picture, edited by
-- the Account itself; the picture held in the `photo` Storage bucket as a List icon is, visible
-- to anyone (a Profile is public), and purged the moment it's replaced (ADR-0006). Run with
-- `supabase test db`. Fixtures are self-contained, except for the purge's Vault secrets, which only
-- seed.sql can supply.
--
-- Accounts: 01 edits its Profile; 02 is anyone else.
begin;
create extension if not exists pgtap;

select plan(26);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919201', 'authenticated', 'authenticated', 'me@picture.test'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919202', 'authenticated', 'authenticated', 'you@picture.test');

select create_profile('91919191-9191-9191-9191-919191919201', 'Pia Picture');
select create_profile('91919191-9191-9191-9191-919191919202', 'Yuri You');
-- Handles are random at creation now (#193); this suite reads Pia's by name.
select set_config('curatr.replacing_handle', 'on', true);
update profile set handle = 'piapicture' where account_id = '91919191-9191-9191-9191-919191919201';
select set_config('curatr.replacing_handle', 'off', true);

-- 02's List with a photo icon, and an Entry Photo on it, for the claim guards to collide with.
insert into list (name, id, account_id, icon)
values ('List', '91919191-9191-9191-9191-919191919210', '91919191-9191-9191-9191-919191919202',
    '{"kind":"photo","photo_id":"91919191-9191-9191-9191-9191919192a0"}');
insert into entry (id, list_id, name)
values ('91919191-9191-9191-9191-919191919220', '91919191-9191-9191-9191-919191919210', 'Theirs');
insert into photo (id, entry_id)
values ('91919191-9191-9191-9191-9191919192e0', '91919191-9191-9191-9191-919191919220');

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919201","role":"authenticated"}';

-- ---------------------------------------------------------------------------------------------
-- Editing one's own Profile
-- ---------------------------------------------------------------------------------------------

update profile
set display_name = 'Pia P.',
    bio = 'Eating my way through Berlin, one burger at a time.',
    picture_photo_id = '91919191-9191-9191-9191-9191919192b0'
where account_id = '91919191-9191-9191-9191-919191919201';

select is(
    (select jsonb_build_object('display_name', display_name, 'bio', bio, 'picture', picture_photo_id)
     from profile where account_id = '91919191-9191-9191-9191-919191919201'),
    '{"display_name":"Pia P.","bio":"Eating my way through Berlin, one burger at a time.","picture":"91919191-9191-9191-9191-9191919192b0"}'::jsonb,
    'an Account edits its own display name, bio and picture'
);

select lives_ok(
    $$ update profile set display_name = null, bio = null where account_id = '91919191-9191-9191-9191-919191919201' $$,
    'a display name and bio can both be cleared'
);

select lives_ok(
    format($$ update profile set bio = %L where account_id = '91919191-9191-9191-9191-919191919201' $$, repeat('b', 160)),
    'a bio may be 160 characters'
);

select throws_ok(
    format($$ update profile set bio = %L where account_id = '91919191-9191-9191-9191-919191919201' $$, repeat('b', 161)),
    '23514',
    null,
    '... but no more'
);

select throws_ok(
    $$ update profile set bio = '   ' where account_id = '91919191-9191-9191-9191-919191919201' $$,
    '23514',
    null,
    'a blank bio is no bio: it''s stored as null, never as whitespace'
);

select throws_ok(
    format($$ update profile set display_name = %L where account_id = '91919191-9191-9191-9191-919191919201' $$, repeat('n', 51)),
    '23514',
    null,
    'a display name may be at most 50 characters'
);

select throws_ok(
    $$ update profile set handle = 'renamed' where account_id = '91919191-9191-9191-9191-919191919201' $$,
    '42501',
    null,
    'the Handle isn''t among what an Account may edit'
);

update profile set bio = 'Not mine to write' where account_id = '91919191-9191-9191-9191-919191919202';

reset role;
select is(
    (select bio from profile where account_id = '91919191-9191-9191-9191-919191919202'),
    null,
    'another Account''s Profile can''t be edited'
);
set role authenticated;

select throws_ok(
    $$ delete from profile where account_id = '91919191-9191-9191-9191-919191919201' $$,
    '42501',
    null,
    'a Profile can''t be deleted on its own: it goes with its Account'
);

-- ---------------------------------------------------------------------------------------------
-- A picture claims only an object nothing else names
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192e0' where account_id = '91919191-9191-9191-9191-919191919201' $$,
    'CT008',
    null,
    'a picture can''t claim another Account''s Entry Photo'
);

select throws_ok(
    $$ update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192a0' where account_id = '91919191-9191-9191-9191-919191919201' $$,
    'CT008',
    null,
    'a picture can''t claim another Account''s List icon'
);

update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192b1'
where account_id = '91919191-9191-9191-9191-919191919201';

select throws_ok(
    $$ select create_list('91919191-9191-9191-9191-919191919211'::uuid, 'Mine', '', '{"kind":"photo","photo_id":"91919191-9191-9191-9191-9191919192b1"}'::jsonb, 'private', true, false, '[]'::jsonb) $$,
    'CT008',
    null,
    'a List icon can''t claim a profile picture'
);

select create_list('91919191-9191-9191-9191-919191919212'::uuid, 'Mine', '', null, 'private', true, false, '[]'::jsonb);

select throws_ok(
    $$ select save_entry('91919191-9191-9191-9191-919191919230'::uuid, '91919191-9191-9191-9191-919191919212'::uuid, 'Mine', null, '[]'::jsonb,
        '[{"id":"91919191-9191-9191-9191-9191919192b1","field_id":null,"position":0}]'::jsonb) $$,
    'CT008',
    null,
    'an Entry Photo can''t claim a profile picture'
);

-- ---------------------------------------------------------------------------------------------
-- Who reaches the picture's bytes
-- ---------------------------------------------------------------------------------------------

select ok(
    can_write_photo('91919191-9191-9191-9191-9191919192b1'),
    'the Account writes its own picture''s bytes'
);

select ok(
    can_view_photo('91919191-9191-9191-9191-9191919192b1'),
    '... and sees them'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919202","role":"authenticated"}';

select ok(
    can_view_photo('91919191-9191-9191-9191-9191919192b1'),
    'anyone signed in sees a profile picture: a Profile is public'
);

select ok(
    not can_write_photo('91919191-9191-9191-9191-9191919192b1'),
    '... but only its Account writes it'
);

reset role;

select is(
    (select array_agg(id) from public_photo_ids(array['91919191-9191-9191-9191-9191919192b1'::uuid]) id),
    array['91919191-9191-9191-9191-9191919192b1'::uuid],
    'a profile picture is signed for the web Profile, to anyone'
);

-- ---------------------------------------------------------------------------------------------
-- What a Profile shows
-- ---------------------------------------------------------------------------------------------

update profile set bio = 'Burgers, mostly.' where account_id = '91919191-9191-9191-9191-919191919201';
-- A Profile is public only while its Account owns a Public List (#193).
update list set visibility = 'public' where id = '91919191-9191-9191-9191-919191919212';

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select is(
    load_profile('piapicture') - 'lists',
    '{"handle":"piapicture","display_name":null,"bio":"Burgers, mostly.","picture_photo_id":"91919191-9191-9191-9191-9191919192b1"}'::jsonb,
    'a Profile shows its bio and picture'
);

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919201","role":"authenticated"}';
update list set visibility = 'private' where id = '91919191-9191-9191-9191-919191919212';

-- ---------------------------------------------------------------------------------------------
-- Purge (ADR-0006)
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919201","role":"authenticated"}';

update profile set bio = 'Burgers, always.' where account_id = '91919191-9191-9191-9191-919191919201';

reset role;
select is(
    (select count(*)::int from photo_purge where photo_id = '91919191-9191-9191-9191-9191919192b1'),
    0,
    'an edit that keeps the picture deletes nothing'
);
set role authenticated;

update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192b2'
where account_id = '91919191-9191-9191-9191-919191919201';

reset role;
select is(
    (select array_agg(photo_id order by photo_id) from photo_purge where photo_id in ('91919191-9191-9191-9191-9191919192b0', '91919191-9191-9191-9191-9191919192b1')),
    array['91919191-9191-9191-9191-9191919192b0'::uuid, '91919191-9191-9191-9191-9191919192b1'::uuid],
    'replacing a picture deletes the old one''s bytes, every time'
);
set role authenticated;

update profile set picture_photo_id = null where account_id = '91919191-9191-9191-9191-919191919201';

reset role;
select is(
    (select count(*)::int from photo_purge where photo_id = '91919191-9191-9191-9191-9191919192b2'),
    1,
    'removing the picture deletes its bytes'
);

update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192b3'
where account_id = '91919191-9191-9191-9191-919191919202';
delete from auth.users where id = '91919191-9191-9191-9191-919191919202';

select is(
    (select count(*)::int from photo_purge where photo_id = '91919191-9191-9191-9191-9191919192b3'),
    1,
    'an Account deleted outright takes its picture''s bytes with it'
);

-- A live picture's bytes, once uploaded, are claimed: the sweep that deletes bytes nothing claims
-- must leave them be.
update profile set picture_photo_id = '91919191-9191-9191-9191-9191919192b4'
where account_id = '91919191-9191-9191-9191-919191919201';
insert into storage.objects (bucket_id, name) values ('photo', '91919191-9191-9191-9191-9191919192b4');
select sweep_photo_purges();

select is(
    (select count(*)::int from photo_purge where photo_id = '91919191-9191-9191-9191-9191919192b4'),
    0,
    'the orphan sweep never takes a live profile picture''s bytes'
);

-- ---------------------------------------------------------------------------------------------
-- Who owns a Watched List
-- ---------------------------------------------------------------------------------------------

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919203', 'authenticated', 'authenticated', 'watcher@picture.test');

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919201","role":"authenticated"}';
select create_list('91919191-9191-9191-9191-919191919213'::uuid, 'Watch me', '', null, 'public', true, false, '[]'::jsonb);

reset role;
create temp table remembered on commit drop as
select token from share_link where list_id = '91919191-9191-9191-9191-919191919213';
grant select on remembered to authenticated;
set role authenticated;

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919203","role":"authenticated"}';
select watch_share_link((select token from remembered));

select is(
    load_watched_lists() -> 0 -> 'owner',
    '{"handle":"piapicture","display_name":null}'::jsonb,
    'a Watched List names its owner, for a link to their Profile'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919201","role":"authenticated"}';
update list set visibility = 'private' where id = '91919191-9191-9191-9191-919191919213';
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919203","role":"authenticated"}';

select is(
    load_watched_lists() -> 0 -> 'owner',
    'null'::jsonb,
    'a dead tile names no owner: nothing about it may say why it died'
);

select * from finish();
rollback;
