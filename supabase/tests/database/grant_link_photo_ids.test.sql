-- SQL-level test suite for #107: a grant-link's preview shows its List's Photos, signed on the
-- strength of the link itself. `grant_link_photo_ids` names the Photos a link may have signed: the
-- live Photos of its List, and the List's photo icon, for exactly as long as `open_grant_link`
-- would open it to the same caller. Run with `supabase test db`. Fixtures are self-contained.
--
-- Accounts: 01 owns both Lists; 02 claims a link; 03 is a stranger holding nothing.
begin;
create extension if not exists pgtap;

select plan(14);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b01', 'authenticated', 'authenticated', 'owner@grantphotos.test'),
    ('00000000-0000-0000-0000-000000000000', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b02', 'authenticated', 'authenticated', 'invitee@grantphotos.test'),
    ('00000000-0000-0000-0000-000000000000', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b03', 'authenticated', 'authenticated', 'stranger@grantphotos.test');

-- Two Private Lists, so a link can be shown to reach only its own. The first has a photo icon.
insert into list (name, id, account_id, visibility, icon)
values
    ('List', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b01', 'private',
        '{"kind":"photo","photo_id":"6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0"}'::jsonb),
    ('List', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b11', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b01', 'private', null);
insert into field (id, list_id, type, name)
values ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b20', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'photo', 'Menu');
insert into entry (id, list_id, name)
values
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b30', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'Kept'),
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b31', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'Doomed'),
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b32', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b11', 'Elsewhere');
insert into photo (id, entry_id, field_id)
values
    -- A Main Photo and a Menu Photo of a live Entry.
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b30', null),
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba1', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b30', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b20'),
    -- A second Menu Photo to delete, and one in an Entry to delete.
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b30', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b20'),
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba3', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b31', null),
    -- The other List's.
    ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bb0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b32', null);

-- Every Photo above, the icon, and the other List's, as one array to ask about.
create temporary table every_photo as
select array_agg(id) || '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0'::uuid as ids
from photo where id::text like '6b6b6b6b-%';
grant select on every_photo to anon, authenticated;

insert into grant_link (token, list_id, permission, expires_at, claimed_at, claimed_by)
values
    ('open-link', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'view', now() + interval '1 day', null, null),
    ('expired-link', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'view', now() - interval '1 second', null, null),
    ('claimed-link', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', 'view', now() + interval '1 day', now(),
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b02');
insert into list_grant (list_id, account_id, permission)
values ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b10', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b02', 'view');

-- ---------------------------------------------------------------------------------------------
-- An open link, signed out or in
-- ---------------------------------------------------------------------------------------------

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select set_eq(
    $$ select grant_link_photo_ids('open-link', (select ids from every_photo)) $$,
    array[
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba1',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba3',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0'
    ]::uuid[],
    'signed out, an open link names its List''s live Photos and its icon, and no other List''s'
);

select is_empty(
    $$ select grant_link_photo_ids('not-a-token-anyone-was-ever-given', (select ids from every_photo)) $$,
    'a token never issued names nothing'
);

select is_empty(
    $$ select grant_link_photo_ids('expired-link', (select ids from every_photo)) $$,
    'an expired link names nothing'
);

select is_empty(
    $$ select grant_link_photo_ids('claimed-link', (select ids from every_photo)) $$,
    'signed out, a claimed link names nothing'
);

set role authenticated;
set request.jwt.claims to '{"sub":"6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b03","role":"authenticated"}';

select set_eq(
    $$ select grant_link_photo_ids('open-link', (select ids from every_photo)) $$,
    array[
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba1',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba3',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0'
    ]::uuid[],
    'signed in, an open link names the same Photos'
);

select is_empty(
    $$ select grant_link_photo_ids('claimed-link', (select ids from every_photo)) $$,
    'a link someone else claimed names nothing'
);

-- ---------------------------------------------------------------------------------------------
-- A link the caller claimed
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b02","role":"authenticated"}';

select set_eq(
    $$ select grant_link_photo_ids('claimed-link', (select ids from every_photo)) $$,
    array[
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba1',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba3',
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0'
    ]::uuid[],
    'the Account that claimed a link, still holding its grant, has it name the Photos'
);

reset role;
delete from list_grant where account_id = '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b02';
set role authenticated;

select is_empty(
    $$ select grant_link_photo_ids('claimed-link', (select ids from every_photo)) $$,
    '... and once that grant is revoked, nothing'
);

-- ---------------------------------------------------------------------------------------------
-- What counts as a live Photo
-- ---------------------------------------------------------------------------------------------

reset role;
update photo set deleted_at = now() where id = '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2';
update entry set deleted_at = now() where id = '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b31';
set role anon;
set request.jwt.claims to '{"role":"anon"}';

select is_empty(
    $$ select grant_link_photo_ids('open-link', array[
        '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba2', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba3'
    ]::uuid[]) $$,
    'a deleted Photo, or one in a deleted Entry, is never named'
);

reset role;
update field set deleted_at = now() where id = '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b20';
set role anon;

select set_eq(
    $$ select grant_link_photo_ids('open-link', (select ids from every_photo)) $$,
    array['6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6ba0', '6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6bc0']::uuid[],
    'a deleted Field''s Photos are never named'
);

-- ---------------------------------------------------------------------------------------------
-- Agreeing with what the link opens
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ select open_grant_link('expired-link') $$,
    'CT010',
    null,
    'the expired link opens nothing either'
);

reset role;
insert into quarantine (account_id, category) values ('6b6b6b6b-6b6b-6b6b-6b6b-6b6b6b6b6b01', 'harassment');
set role anon;

select is_empty(
    $$ select grant_link_photo_ids('open-link', (select ids from every_photo)) $$,
    'a Quarantined owner''s open link names nothing'
);

select throws_ok(
    $$ select open_grant_link('open-link') $$,
    'CT010',
    null,
    '... just as it opens nothing'
);

reset role;

-- ---------------------------------------------------------------------------------------------
-- Who may ask
-- ---------------------------------------------------------------------------------------------

select ok(
    has_function_privilege('anon', 'grant_link_photo_ids(text, uuid[])', 'execute')
        and has_function_privilege('authenticated', 'grant_link_photo_ids(text, uuid[])', 'execute'),
    'anyone holding a link may ask, signed in or out: it names nothing open_grant_link doesn''t already show'
);

select * from finish();
rollback;
