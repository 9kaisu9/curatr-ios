-- SQL-level test suite for #91: every Account's Handle and its Profile (CONTEXT.md's Handle and
-- Profile). Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 is Kai Su, who owns two Lists; 02 is a second Kai Su; 03 signed in with no name at
-- all; 04 has a name only in what sign-in recorded; 05 is invited to edit 01's Public List, 06 to
-- view it.
begin;
create extension if not exists pgtap;

select plan(36);

insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data)
values
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919101', 'authenticated', 'authenticated', 'kai@profile.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919102', 'authenticated', 'authenticated', 'kai2@profile.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919103', 'authenticated', 'authenticated', 'nameless@profile.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919104', 'authenticated', 'authenticated', 'meta@profile.test', '{"full_name":"Mia Meta"}'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919105', 'authenticated', 'authenticated', 'editor@profile.test', '{}'),
    ('00000000-0000-0000-0000-000000000000', '91919191-9191-9191-9191-919191919106', 'authenticated', 'authenticated', 'viewer@profile.test', '{}');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

-- ---------------------------------------------------------------------------------------------
-- Handle candidates: a pure function of the display name
-- ---------------------------------------------------------------------------------------------

select is(
    (select array_agg(c) from (select handle_candidates('Kai Su') c limit 3) t),
    array['kaisu', 'kaisu2', 'kaisu3'],
    'a display name slugifies to its lowercase letters and digits, then numeric suffixes'
);

select is(
    (select handle_candidates('José Núñez') limit 1),
    'josenunez',
    'accents fold to their plain letters'
);

select is(
    (select handle_candidates('Ana_B-2!') limit 1),
    'ana_b2',
    'underscores survive; every other character is stripped'
);

select is(
    (select array_agg(c) from (select handle_candidates('Bartholomew Montgomery-Smythe') c limit 2) t),
    array['bartholomewmontgomer', 'bartholomewmontgome2'],
    'a long name is cut to 20 characters, and cut further to fit its suffix'
);

select is(
    (select count(*)::int from handle_candidates('Al')),
    0,
    'fewer than three usable characters yields no candidate'
);

select is(
    (select count(*)::int from handle_candidates('李小龍')),
    0,
    'a name with nothing that slugifies yields no candidate'
);

select is(
    (select count(*)::int from handle_candidates(null)),
    0,
    'no name yields no candidate'
);

select is(
    (select count(*)::int from handle_candidates('Curatr')),
    0,
    'the brand name is reserved, suffixed or not: curatr2 would pass for Curatr too'
);

select is(
    (select count(*)::int from handle_candidates('Support')),
    0,
    'an operational address is reserved'
);

select is(
    (select count(*)::int from handle_candidates('share')),
    0,
    'a route segment is reserved'
);

select is(
    (select count(*)::int from handle_candidates('Kai Su') c where c !~ '^[a-z0-9_]{3,20}$'),
    0,
    'every candidate is a valid Handle'
);

-- ---------------------------------------------------------------------------------------------
-- ensure_profile: the Handle is assigned once, at the Account's first sign-in
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919101","role":"authenticated"}';

select is(
    ensure_profile('  Kai Su  '),
    '{"handle":"kaisu","display_name":"Kai Su"}'::jsonb,
    'the first sign-in assigns a Handle from the display name, and keeps the name'
);

select is(
    ensure_profile('Someone Else'),
    '{"handle":"kaisu","display_name":"Kai Su"}'::jsonb,
    'signing in again changes nothing: the Handle is assigned once'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919102","role":"authenticated"}';

select is(
    ensure_profile('Kai Su') ->> 'handle',
    'kaisu2',
    'a taken Handle takes the next numeric suffix'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919103","role":"authenticated"}';

select matches(
    ensure_profile(null) ->> 'handle',
    '^user_[a-z0-9]{10}$',
    'no name at all gets a random Handle'
);

select is(
    (select display_name from profile where account_id = '91919191-9191-9191-9191-919191919103'),
    null,
    '... and no display name, never the email'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919104","role":"authenticated"}';

select is(
    ensure_profile(''),
    '{"handle":"miameta","display_name":"Mia Meta"}'::jsonb,
    'with no name given, the name sign-in recorded is used'
);

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919105","role":"authenticated"}';
select ensure_profile('Eddie Editor');
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919106","role":"authenticated"}';
select ensure_profile('Vic Viewer');

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select throws_ok(
    $$ select ensure_profile('Anon') $$,
    '42501',
    null,
    'signed out, there is no Account to give a Profile'
);

-- ---------------------------------------------------------------------------------------------
-- A Handle is immutable, and the row is its owner's alone to read directly
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919101","role":"authenticated"}';

select throws_ok(
    $$ update profile set handle = 'newname' where account_id = '91919191-9191-9191-9191-919191919101' $$,
    '42501',
    null,
    'the owner can''t rename their Handle'
);

select is(
    (select count(*)::int from profile where account_id <> '91919191-9191-9191-9191-919191919101'),
    0,
    'another Account''s profile row isn''t readable directly'
);

reset role;

select throws_ok(
    $$ update profile set handle = 'renamed' where account_id = '91919191-9191-9191-9191-919191919101' $$,
    'CT011',
    null,
    'not even the database owner can rename a Handle: no rename, no reclaim'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select throws_ok(
    $$ select count(*) from profile $$,
    '42501',
    null,
    'signed out, the profile table isn''t readable at all'
);

-- ---------------------------------------------------------------------------------------------
-- load_profile: what /@handle shows, to anyone
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919101","role":"authenticated"}';

select create_list('91919191-9191-9191-9191-919191919110'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select create_list('91919191-9191-9191-9191-919191919111'::uuid, 'Burgers of Berlin', 'Best first', '{"kind":"symbol","name":"fork.knife","icon_color":"black","background_color":"orange"}'::jsonb, 'public', true, false, '[]'::jsonb);

insert into remembered values
    ('edit_link', create_grant_link('91919191-9191-9191-9191-919191919111'::uuid, 'edit')),
    ('view_link', create_grant_link('91919191-9191-9191-9191-919191919111'::uuid, 'view'));

set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919105","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'edit_link'));
select create_list('91919191-9191-9191-9191-919191919112'::uuid, 'Eddie''s own', '', null, 'public', true, false, '[]'::jsonb);
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919106","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'view_link'));

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select is(
    load_profile('kaisu') - 'lists' - 'bio' - 'picture_photo_id',
    '{"handle":"kaisu","display_name":"Kai Su"}'::jsonb,
    'signed out, a Profile shows its Handle and display name'
);

select is(
    (select jsonb_agg(l -> 'details' ->> 'name') from jsonb_array_elements(load_profile('kaisu') -> 'lists') l),
    '["Burgers of Berlin"]'::jsonb,
    'it lists the Account''s Public Lists, never a Private one'
);

select is(
    (load_profile('kaisu') -> 'lists' -> 0 -> 'details') - 'visibility',
    '{"name":"Burgers of Berlin","description":"Best first","icon":{"kind":"symbol","name":"fork.knife","icon_color":"black","background_color":"orange"}}'::jsonb,
    'each List carries its name, description and icon, for its card'
);

reset role;
select is(
    load_profile('kaisu') -> 'lists' -> 0 ->> 'share_token',
    (select token from share_link where list_id = '91919191-9191-9191-9191-919191919111'),
    'each List carries its Share Link, which its card opens'
);
set role anon;

select is(
    load_profile('kaisu') -> 'lists' -> 0 -> 'owner',
    'null'::jsonb,
    'an Account''s own List names no other owner'
);

select is(
    (select jsonb_agg(jsonb_build_array(l -> 'details' ->> 'name', l -> 'owner' ->> 'handle') order by l -> 'details' ->> 'name')
     from jsonb_array_elements(load_profile('eddieeditor') -> 'lists') l),
    '[["Burgers of Berlin", "kaisu"], ["Eddie''s own", null]]'::jsonb,
    'a Public List the Account holds an edit grant on is listed too, with its owner'
);

select is(
    jsonb_array_length(load_profile('vicviewer') -> 'lists'),
    0,
    'a view grant puts nothing on a Profile'
);

select is(
    load_profile('KaiSu') ->> 'handle',
    'kaisu',
    'a Handle is found whatever its case in the address'
);

select throws_ok(
    $$ select load_profile('nobody_here') $$,
    'CT010',
    null,
    'a Handle nobody holds is the same "no such link" as a dead Share Link'
);

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919101","role":"authenticated"}';
update list set visibility = 'private' where id = '91919191-9191-9191-9191-919191919111';
set role anon;
set request.jwt.claims to '{"role":"anon"}';

select is(
    jsonb_array_length(load_profile('kaisu') -> 'lists'),
    0,
    'a List set Private leaves the Profile at once'
);

select is(
    (select jsonb_agg(l -> 'details' ->> 'name') from jsonb_array_elements(load_profile('eddieeditor') -> 'lists') l),
    '["Eddie''s own"]'::jsonb,
    '... the edit grant-holder''s Profile too'
);

-- ---------------------------------------------------------------------------------------------
-- Who a List belongs to, wherever someone else sees it
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"91919191-9191-9191-9191-919191919101","role":"authenticated"}';
update list set visibility = 'public' where id = '91919191-9191-9191-9191-919191919111';
set role anon;
set request.jwt.claims to '{"role":"anon"}';

reset role;
insert into remembered
select 'share_token', token from share_link where list_id = '91919191-9191-9191-9191-919191919111';
set role anon;

select is(
    open_share_link((select value from remembered where key = 'share_token')) -> 'owner',
    '{"handle":"kaisu","display_name":"Kai Su"}'::jsonb,
    'a Share Link''s List names its owner, for a link to their Profile'
);

-- ---------------------------------------------------------------------------------------------
-- The name an owner sees for a grant-holder: never the email
-- ---------------------------------------------------------------------------------------------

reset role;

select is(
    account_display_name('91919191-9191-9191-9191-919191919103'),
    (select '@' || handle from profile where account_id = '91919191-9191-9191-9191-919191919103'),
    'an Account with no display name goes by its Handle'
);

select is(
    account_display_name('91919191-9191-9191-9191-919191919101'),
    'Kai Su',
    'an Account with a display name goes by it'
);

select * from finish();
rollback;
