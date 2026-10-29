-- SQL-level test suite for #111: the Share Link page's Photos signed on the strength of the
-- current link. `share_link_photo_ids` signs only the live Photos of the List a token opens right
-- now, and `public_photo_ids` -- the token-less path the web Profile still needs -- no longer signs
-- any Entry's Photo. Run with `supabase test db`. Fixtures are self-contained, except for the
-- purge's Vault secrets, which only seed.sql can supply.
begin;
create extension if not exists pgtap;

select plan(12);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a01', 'authenticated', 'authenticated', 'owner@signing.test');

-- Two Public Lists, so a token can be shown to reach only its own.
insert into list (name, id, account_id, visibility)
values
    ('List', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a01', 'public'),
    ('List', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a11', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a01', 'public');
insert into field (id, list_id, type, name)
values ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a20', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10', 'photo', 'Menu');
insert into entry (id, list_id, name)
values
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a30', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10', 'Kept'),
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a31', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10', 'Doomed'),
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a32', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a11', 'Elsewhere');
insert into photo (id, entry_id, field_id)
values
    -- A Main Photo and a Menu Photo of a live Entry.
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa0', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a30', null),
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa1', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a30', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a20'),
    -- A second Menu Photo to delete, and one in an Entry to delete.
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa2', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a30', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a20'),
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa3', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a31', null),
    -- The other Public List's.
    ('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ab0', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a32', null);

create temporary table every_photo as
select array_agg(id) as ids from photo where id::text like '5a5a5a5a-%';
grant select on every_photo to authenticated;

create temporary table old_token as
select token from share_link where list_id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10';
grant select on old_token to authenticated;

-- Who may ask

set role authenticated;
set request.jwt.claims to '{"sub":"5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a01","role":"authenticated"}';

select throws_ok(
    $$ select share_link_photo_ids((select token from old_token), (select ids from every_photo)) $$,
    '42501',
    null,
    'a client cannot ask which Photos a Share Link signs, even its List''s owner'
);

reset role;

-- What the current token signs

select set_eq(
    $$ select share_link_photo_ids((select token from old_token), (select ids from every_photo)) $$,
    array[
        '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa0', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa1',
        '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa2', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa3'
    ]::uuid[],
    'the current token signs its List''s live Photos, Main and Field ones alike, and no other List''s'
);

select is_empty(
    $$ select share_link_photo_ids('not-a-token-anyone-was-ever-given', (select ids from every_photo)) $$,
    'a token never issued signs nothing'
);

update photo set deleted_at = now() where id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa2';
update entry set deleted_at = now() where id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a31';

select is_empty(
    $$ select share_link_photo_ids((select token from old_token), array[
        '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa2', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa3'
    ]::uuid[]) $$,
    'a deleted Photo, or one in a deleted Entry, is never signed'
);

update field set deleted_at = now() where id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a20';

select set_eq(
    $$ select share_link_photo_ids((select token from old_token), (select ids from every_photo)) $$,
    array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa0']::uuid[],
    'a deleted Field''s Photos are never signed'
);

-- Regenerating

set role authenticated;
select lives_ok(
    $$ select regenerate_share_link('5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10') $$,
    'the owner regenerates the Share Link'
);
reset role;

select is_empty(
    $$ select share_link_photo_ids((select token from old_token), (select ids from every_photo)) $$,
    'the regenerated token signs nothing, even ids taken from its old page'
);

select set_eq(
    $$ select share_link_photo_ids(
        (select token from share_link where list_id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10'),
        (select ids from every_photo)) $$,
    array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa0']::uuid[],
    'the new token signs what the old one did'
);

-- Going Private

create temporary table current_token as
select token from share_link where list_id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10';

update list set visibility = 'private' where id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a10';

select is_empty(
    $$ select share_link_photo_ids((select token from current_token), (select ids from every_photo)) $$,
    'a List set Private makes its token sign nothing'
);

-- The token-less path

select is_empty(
    $$ select public_photo_ids(array[
        '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5aa0', '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ab0'
    ]::uuid[]) $$,
    'without a token, no Entry''s Photo is signed, even in a Public List'
);

update list set icon = '{"kind":"photo","photo_id":"5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ac0"}'::jsonb
where id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a11';

select set_eq(
    $$ select public_photo_ids(array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ac0']::uuid[]) $$,
    array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ac0']::uuid[],
    '... but a Public List''s icon still is, for the web Profile'
);

select set_eq(
    $$ select share_link_photo_ids(
        (select token from share_link where list_id = '5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5a11'),
        array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ac0']::uuid[]) $$,
    array['5a5a5a5a-5a5a-5a5a-5a5a-5a5a5a5a5ac0']::uuid[],
    'a Share Link signs its List''s icon too: the app''s preview of it shows one (#107)'
);

select * from finish();
rollback;
