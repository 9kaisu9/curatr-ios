-- SQL-level test suite for #197: Account Removal. An operator removes an Account; from that moment
-- it is Quarantined -- its Public Lists Private, others' grants cut off, every write refused, now
-- with 'CT018' -- and its Voice Entry transcripts are gone. It stays signed in, and is told the
-- reason and when the 30 days end. Curatr alone can reverse it within them; after them, the sweep
-- ends the Account as Account Deletion does. Run with `supabase test db`. Fixtures are
-- self-contained, independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 is removed, owning a Public List (L1, with Entry E1) and a Private one (L2), and
-- holding an edit grant on L3, where it added Entry E3; 02 holds an edit grant on L1 and owns L3;
-- 03 is removed by mistake, then reversed; 04 was removed 29 days ago, so its 30 days aren't over.
begin;
create extension if not exists pgtap;

select plan(37);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '19719719-7197-1971-9719-719719719701', 'authenticated', 'authenticated', 'removed@account-removal.test'),
    ('00000000-0000-0000-0000-000000000000', '19719719-7197-1971-9719-719719719702', 'authenticated', 'authenticated', 'editor@account-removal.test'),
    ('00000000-0000-0000-0000-000000000000', '19719719-7197-1971-9719-719719719703', 'authenticated', 'authenticated', 'mistaken@account-removal.test'),
    ('00000000-0000-0000-0000-000000000000', '19719719-7197-1971-9719-719719719704', 'authenticated', 'authenticated', 'not-yet@account-removal.test');

insert into auth.sessions (id, user_id)
values ('19719719-7197-1971-9719-719719719781', '19719719-7197-1971-9719-719719719701');

insert into voice_entry_transcript (account_id, transcript)
values
    ('19719719-7197-1971-9719-719719719701', 'Padella, cacio e pepe'),
    ('19719719-7197-1971-9719-719719719702', 'Bao, pork belly');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

set role authenticated;

set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719701","role":"authenticated"}';
select ensure_profile('Removed');
select create_list('19719719-7197-1971-9719-719719719710'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
select create_list('19719719-7197-1971-9719-719719719711'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select save_entry('19719719-7197-1971-9719-719719719720'::uuid, '19719719-7197-1971-9719-719719719710'::uuid, 'Padella', null, '[]'::jsonb);
insert into remembered values
    ('l1_edit_link', create_grant_link('19719719-7197-1971-9719-719719719710'::uuid, 'edit'));

set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719702","role":"authenticated"}';
select create_list('19719719-7197-1971-9719-719719719712'::uuid, 'Someone else''s', '', null, 'private', true, false, '[]'::jsonb);
insert into remembered values
    ('l3_edit_link', create_grant_link('19719719-7197-1971-9719-719719719712'::uuid, 'edit'));
select claim_grant_link((select value from remembered where key = 'l1_edit_link'));

set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719701","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'l3_edit_link'));
select save_entry('19719719-7197-1971-9719-719719719722'::uuid, '19719719-7197-1971-9719-719719719712'::uuid, 'Added by the removed', null, '[]'::jsonb);

set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719703","role":"authenticated"}';
select create_list('19719719-7197-1971-9719-719719719713'::uuid, 'Mistaken''s', '', null, 'public', true, false, '[]'::jsonb);

reset role;
reset request.jwt.claims;

-- ---------------------------------------------------------------------------------------------
-- Who may remove
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719702","role":"authenticated"}';
select throws_ok(
    $$ select remove_account('19719719-7197-1971-9719-719719719701'::uuid, 'under_minimum_age') $$,
    '42501', null,
    'no Account can remove another'
);
select throws_ok(
    $$ select reverse_account_removal('19719719-7197-1971-9719-719719719701'::uuid) $$,
    '42501', null,
    'nor reverse a Removal'
);
select throws_ok($$ select count(*) from account_removal $$, '42501', null, 'no Account reads the Removal table');
reset role;
reset request.jwt.claims;

select throws_ok(
    $$ select remove_account(gen_random_uuid(), 'under_minimum_age') $$,
    'P0002', null,
    'removing an Account that doesn''t exist is refused'
);

-- ---------------------------------------------------------------------------------------------
-- Removing
-- ---------------------------------------------------------------------------------------------

select is(
    remove_account('19719719-7197-1971-9719-719719719701', 'under_minimum_age'),
    now() + interval '30 days',
    'removing answers when the 30 days end'
);
select is(
    remove_account('19719719-7197-1971-9719-719719719701', 'proscribed_organisation'),
    now() + interval '30 days',
    'removing again keeps the date'
);
select is(
    (select reason::text from account_removal where account_id = '19719719-7197-1971-9719-719719719701'),
    'proscribed_organisation',
    'and records the newer reason'
);
select remove_account('19719719-7197-1971-9719-719719719701', 'under_minimum_age');

select is(
    (select category::text from quarantine where account_id = '19719719-7197-1971-9719-719719719701'),
    'other',
    'it starts as a Quarantine'
);
select is(
    (select visibility::text from list where id = '19719719-7197-1971-9719-719719719710'),
    'private',
    'its Public List flips Private at once'
);
select is(
    (select count(*)::int from share_link where list_id = '19719719-7197-1971-9719-719719719710'),
    0,
    'ending its Share Link'
);
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '19719719-7197-1971-9719-719719719701'),
    0,
    'its Voice Entry transcripts are erased the moment it''s removed'
);
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '19719719-7197-1971-9719-719719719702'),
    1,
    'no other Account''s transcripts are touched'
);
select is(
    (select count(*)::int from auth.sessions where user_id = '19719719-7197-1971-9719-719719719701'),
    1,
    'it stays signed in, so it can be told'
);

insert into voice_entry_transcript (account_id, transcript)
values ('19719719-7197-1971-9719-719719719701', 'Arrived late');
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '19719719-7197-1971-9719-719719719701'),
    0,
    'a transcript arriving after the Removal is not kept'
);

-- ---------------------------------------------------------------------------------------------
-- The removed Account: inert, told why, and cut off from others
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719701","role":"authenticated"}';

select throws_ok(
    $$ select save_entry(gen_random_uuid(), '19719719-7197-1971-9719-719719719711'::uuid, 'New', null, '[]'::jsonb) $$,
    'CT018', 'this Account has been removed', 'it cannot add an Entry to its own List'
);
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '19719719-7197-1971-9719-719719719712'::uuid, 'Elsewhere', null, '[]'::jsonb) $$,
    'CT018', 'this Account has been removed', 'nor to a List it holds an edit grant on'
);
select throws_ok(
    $$ update list set visibility = 'public' where id = '19719719-7197-1971-9719-719719719711' $$,
    'CT018', 'this Account has been removed', 'nor Share a List'
);
select throws_ok(
    $$ select create_grant_link('19719719-7197-1971-9719-719719719711'::uuid, 'view') $$,
    'CT018', 'this Account has been removed', 'nor grant Permission'
);
select throws_ok(
    $$ update profile set bio = 'Still here' where account_id = '19719719-7197-1971-9719-719719719701' $$,
    'CT018', 'this Account has been removed', 'nor edit its Profile'
);
select is(
    (select count(*)::int from list where account_id = '19719719-7197-1971-9719-719719719701'),
    2,
    'it still reads its own Lists'
);

select is(
    load_moderation_notices() -> 'removal',
    jsonb_build_object('reason', 'under_minimum_age', 'ends_at', now() + interval '30 days'),
    'it is told the reason and when the 30 days end'
);
select lives_ok($$ select request_account_deletion() $$, 'it can still ask for Account Deletion');

set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719702","role":"authenticated"}';
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '19719719-7197-1971-9719-719719719710'::uuid, 'Grant-holder adds', null, '[]'::jsonb) $$,
    '42501', null,
    'a grant on its List stops working'
);
select is(load_moderation_notices() -> 'removal', 'null'::jsonb, 'another Account is told of no Removal');

reset role;
reset request.jwt.claims;

-- Signing in again cancels Account Deletion, never a Removal.
insert into auth.sessions (id, user_id)
values ('19719719-7197-1971-9719-719719719782', '19719719-7197-1971-9719-719719719701');
select is(
    (select count(*)::int from account_removal where account_id = '19719719-7197-1971-9719-719719719701'),
    1,
    'signing in does not undo a Removal'
);
select is(
    (select count(*)::int from account_deletion where account_id = '19719719-7197-1971-9719-719719719701'),
    0,
    'though it cancels the Account''s own deletion request, as always'
);

select throws_ok(
    $$ select lift_quarantine('19719719-7197-1971-9719-719719719701'::uuid) $$,
    'CT018', null,
    'lifting only the Quarantine underneath is refused'
);

-- ---------------------------------------------------------------------------------------------
-- A mistaken Removal, reversed
-- ---------------------------------------------------------------------------------------------

select remove_account('19719719-7197-1971-9719-719719719703', 'under_minimum_age');
select lives_ok(
    $$ select reverse_account_removal('19719719-7197-1971-9719-719719719703'::uuid) $$,
    'Curatr can reverse a Removal within the 30 days'
);
select is(
    (select count(*)::int from quarantine where account_id = '19719719-7197-1971-9719-719719719703'),
    0,
    'which lifts the Quarantine with it'
);
select is(
    (select visibility::text from list where id = '19719719-7197-1971-9719-719719719713'),
    'private',
    'its Lists stay Private: going Public again is its own call'
);

set role authenticated;
set request.jwt.claims to '{"sub":"19719719-7197-1971-9719-719719719703","role":"authenticated"}';
select lives_ok(
    $$ select save_entry(gen_random_uuid(), '19719719-7197-1971-9719-719719719713'::uuid, 'Back again', null, '[]'::jsonb) $$,
    'and it can write again'
);
reset role;
reset request.jwt.claims;

select throws_ok(
    $$ select reverse_account_removal('19719719-7197-1971-9719-719719719703'::uuid) $$,
    'P0002', null,
    'reversing an Account that isn''t removed is refused'
);

-- ---------------------------------------------------------------------------------------------
-- The 30 days end
-- ---------------------------------------------------------------------------------------------

select remove_account('19719719-7197-1971-9719-719719719704', 'under_minimum_age');
update account_removal set removed_at = now() - interval '30 days 1 minute'
where account_id = '19719719-7197-1971-9719-719719719701';
update account_removal set removed_at = now() - interval '29 days'
where account_id = '19719719-7197-1971-9719-719719719704';

select lives_ok($$ select sweep_account_deletions() $$, 'the sweep runs');

select is(
    (select count(*)::int from list where account_id = '19719719-7197-1971-9719-719719719701'),
    0,
    'every List the removed Account owned is deleted outright'
);
select is(
    (select count(*)::int from entry where id = '19719719-7197-1971-9719-719719719722' and deleted_at is null),
    1,
    'an Entry it added to another Account''s List is untouched'
);
select is(
    (select count(*)::int from auth.users where id = '19719719-7197-1971-9719-719719719701'),
    0,
    'and the Account itself is gone'
);
select is(
    (select count(*)::int from auth.users where id = '19719719-7197-1971-9719-719719719704'),
    1,
    'an Account whose 30 days aren''t over is not ended'
);

select * from finish();
rollback;
