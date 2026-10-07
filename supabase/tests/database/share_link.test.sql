-- SQL-level test suite for #87: a List's Share Link token, which exists exactly while the List is
-- Public (ADR-0004), is regenerable by the owner, and can't be changed by anyone else. Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per #63's
-- precedent.
begin;
create extension if not exists pgtap;

select plan(24);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '87878787-8787-8787-8787-878787878701', 'authenticated', 'authenticated', 'owner@share-link.test'),
    ('00000000-0000-0000-0000-000000000000', '87878787-8787-8787-8787-878787878702', 'authenticated', 'authenticated', 'other@share-link.test');

set role authenticated;
set request.jwt.claims to '{"sub":"87878787-8787-8787-8787-878787878701","role":"authenticated"}';

select create_list('87878787-8787-8787-8787-878787878710'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select create_list('87878787-8787-8787-8787-878787878711'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);

-- ---------------------------------------------------------------------------------------------
-- The token comes and goes with Visibility
-- ---------------------------------------------------------------------------------------------

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878710'),
    0,
    'a List created Private has no Share Link'
);

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    1,
    'a List created Public has a Share Link from the start'
);

select matches(
    (select token from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    '^[A-Za-z0-9_-]{32}$',
    'the token is 32 URL-safe characters (192 random bits)'
);

-- The same plain `list` update `saveListDetails` sends.
update list set visibility = 'public' where id = '87878787-8787-8787-8787-878787878710';

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878710'),
    1,
    'going Public creates a Share Link'
);

select isnt(
    (select token from share_link where list_id = '87878787-8787-8787-8787-878787878710'),
    (select token from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    'two Lists never share a token'
);

create temp table remembered_token on commit drop as
select token from share_link where list_id = '87878787-8787-8787-8787-878787878711';
grant select on remembered_token to authenticated;

-- An edit-List save rewrites Visibility even when it hasn't changed.
update list set visibility = 'public', name = 'Public one, renamed' where id = '87878787-8787-8787-8787-878787878711';

select is(
    (select token from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    (select token from remembered_token),
    'saving a Public List''s details without changing Visibility keeps its token'
);

update list set visibility = 'private' where id = '87878787-8787-8787-8787-878787878710';

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878710'),
    0,
    'going Private removes the Share Link'
);

-- ---------------------------------------------------------------------------------------------
-- regenerate_share_link
-- ---------------------------------------------------------------------------------------------

select isnt(
    (select regenerate_share_link('87878787-8787-8787-8787-878787878711'::uuid)),
    (select token from remembered_token),
    'regenerating returns a new token'
);

select is(
    (select count(*)::int from share_link where token = (select token from remembered_token)),
    0,
    'regenerating leaves the old token resolving to nothing'
);

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    1,
    'regenerating replaces the token rather than adding a second one'
);

select throws_ok(
    $$ select regenerate_share_link('87878787-8787-8787-8787-878787878710'::uuid) $$,
    'CT009',
    null,
    'a Private List has no Share Link to regenerate'
);

-- ---------------------------------------------------------------------------------------------
-- No direct writes, even by the owner: the token only ever changes through Visibility or
-- regenerate_share_link, which is what keeps the two coupled.
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ insert into share_link (list_id, token) values ('87878787-8787-8787-8787-878787878710', 'chosen-by-the-client-not-random') $$,
    '42501',
    null,
    'the owner cannot insert a token of their own choosing'
);

select is_empty(
    $$ update share_link set token = 'chosen-by-the-client-not-random'
       where list_id = '87878787-8787-8787-8787-878787878711' returning 1 $$,
    'the owner cannot overwrite a token directly'
);

select is_empty(
    $$ delete from share_link where list_id = '87878787-8787-8787-8787-878787878711' returning 1 $$,
    'the owner cannot delete a token while the List stays Public'
);

delete from remembered_token;
insert into remembered_token
select token from share_link where list_id = '87878787-8787-8787-8787-878787878711';

-- ---------------------------------------------------------------------------------------------
-- Another Account
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"87878787-8787-8787-8787-878787878702","role":"authenticated"}';

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    0,
    'another Account cannot read the owner''s token'
);

select is_empty(
    $$ update list set visibility = 'private'
       where id = '87878787-8787-8787-8787-878787878711' returning 1 $$,
    'another Account cannot set the owner''s List Private'
);

select is_empty(
    $$ update list set visibility = 'public'
       where id = '87878787-8787-8787-8787-878787878710' returning 1 $$,
    'another Account cannot set the owner''s List Public'
);

select throws_ok(
    $$ insert into share_link (list_id, token) values ('87878787-8787-8787-8787-878787878710', 'chosen-by-the-client-not-random') $$,
    '42501',
    null,
    'another Account cannot insert a token onto the owner''s List'
);

select throws_ok(
    $$ select regenerate_share_link('87878787-8787-8787-8787-878787878711'::uuid) $$,
    'CT002',
    null,
    'another Account cannot regenerate the owner''s token, and is told the List doesn''t exist'
);

-- ---------------------------------------------------------------------------------------------
-- No Account at all
-- ---------------------------------------------------------------------------------------------

reset role;
set role anon;
set request.jwt.claims to '{"role":"anon"}';

select throws_ok(
    $$ select token from share_link $$,
    '42501',
    null,
    'an anonymous caller cannot read tokens directly -- resolving one is the Share Link page''s job'
);

select throws_ok(
    $$ select regenerate_share_link('87878787-8787-8787-8787-878787878711'::uuid) $$,
    '42501',
    null,
    'an anonymous caller cannot regenerate a token'
);

reset role;

select is(
    (select visibility::text from list where id = '87878787-8787-8787-8787-878787878711'),
    'public',
    'the owner''s List is still Public after another Account''s attempts'
);

select is(
    (select token from share_link where list_id = '87878787-8787-8787-8787-878787878711'),
    (select token from remembered_token),
    'the owner''s token is unchanged after another Account''s attempts'
);

select is(
    (select count(*)::int from share_link where list_id = '87878787-8787-8787-8787-878787878710'),
    0,
    'the owner''s Private List is still without a Share Link after another Account''s attempts'
);

select * from finish();
rollback;
