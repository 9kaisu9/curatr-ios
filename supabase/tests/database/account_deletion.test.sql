-- SQL-level test suite for #95: Account Deletion. Requesting it erases the Account's Voice Entry
-- transcripts at once, signs it out everywhere, and leaves it inert for a 30-day grace period --
-- unable to write, Share or grant, while everything it owns keeps working for everyone else.
-- Signing in again before the window closes cancels it. When the window closes, the sweep deletes
-- every List it owns outright, then the Account. Run with `supabase test db`. Fixtures are
-- self-contained, independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 requests deletion, owning a Public List (L1, with Entry E1) and a Private one (L2),
-- and holding an edit grant on L3, where it added Entry E3; 02 holds an edit grant on L1 and owns
-- L3; 03 Watches L1 through its Share Link; 04 requests deletion and then signs in again; 05
-- requested deletion 29 days ago, so its window hasn't closed. 01 also holds an App Store
-- subscription, bought with its id as the `appAccountToken`.
begin;
create extension if not exists pgtap;

select plan(45);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959501', 'authenticated', 'authenticated', 'leaving@account-deletion.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959502', 'authenticated', 'authenticated', 'editor@account-deletion.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959503', 'authenticated', 'authenticated', 'watcher@account-deletion.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959504', 'authenticated', 'authenticated', 'returning@account-deletion.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959505', 'authenticated', 'authenticated', 'not-yet@account-deletion.test');

-- A signed-in session for 01 and 02 on some other device, as GoTrue would record one.
insert into auth.sessions (id, user_id)
values
    ('95959595-9595-9595-9595-959595959581', '95959595-9595-9595-9595-959595959501'),
    ('95959595-9595-9595-9595-959595959582', '95959595-9595-9595-9595-959595959502');

insert into voice_entry_transcript (account_id, transcript)
values
    ('95959595-9595-9595-9595-959595959501', 'Padella, cacio e pepe, ten out of ten'),
    ('95959595-9595-9595-9595-959595959501', 'Dishoom, black daal'),
    ('95959595-9595-9595-9595-959595959502', 'Bao, pork belly');

insert into app_store_subscription (account_id, original_transaction_id, product_id, environment, expires_at, signed_at)
values (
    '95959595-9595-9595-9595-959595959501', 'otx-1', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '1 month', now()
);

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon;

set role authenticated;

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select ensure_profile('Leaving Soon');
select create_list('95959595-9595-9595-9595-959595959510'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
select create_list('95959595-9595-9595-9595-959595959511'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select save_entry('95959595-9595-9595-9595-959595959520'::uuid, '95959595-9595-9595-9595-959595959510'::uuid, 'Padella', null, '[]'::jsonb);
insert into remembered values
    ('l1_edit_link', create_grant_link('95959595-9595-9595-9595-959595959510'::uuid, 'edit'));

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959502","role":"authenticated"}';
select create_list('95959595-9595-9595-9595-959595959512'::uuid, 'Someone else''s', '', null, 'private', true, false, '[]'::jsonb);
insert into remembered values
    ('l3_edit_link', create_grant_link('95959595-9595-9595-9595-959595959512'::uuid, 'edit'));
select claim_grant_link((select value from remembered where key = 'l1_edit_link'));

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'l3_edit_link'));
select save_entry('95959595-9595-9595-9595-959595959522'::uuid, '95959595-9595-9595-9595-959595959512'::uuid, 'Added by the leaver', null, '[]'::jsonb);

reset role;
insert into remembered select 'l1_token', token from share_link where list_id = '95959595-9595-9595-9595-959595959510';
insert into remembered select 'handle', handle from profile where account_id = '95959595-9595-9595-9595-959595959501';
set role authenticated;

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959503","role":"authenticated"}';
select watch_share_link((select value from remembered where key = 'l1_token'));

-- ---------------------------------------------------------------------------------------------
-- Requesting deletion
-- ---------------------------------------------------------------------------------------------

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok(
    $$ select request_account_deletion() $$,
    '42501', null,
    'a visitor with no Account has nothing to delete'
);

set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';

select is(
    request_account_deletion(),
    now() + interval '30 days',
    'requesting deletion answers when the grace period ends: 30 days on'
);

select is(
    request_account_deletion(),
    now() + interval '30 days',
    'asking again changes nothing'
);

select throws_ok($$ select count(*) from account_deletion $$, '42501', null, 'no Account reads the deletion table');

reset role;
reset request.jwt.claims;

select is(
    (select count(*)::int from voice_entry_transcript where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'its Voice Entry transcripts are erased the moment it asks, not held for the 30 days'
);
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '95959595-9595-9595-9595-959595959502'),
    1,
    'no other Account''s transcripts are touched'
);

select is(
    (select count(*)::int from auth.sessions where user_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'it is signed out everywhere, so returning means signing in again'
);
select is(
    (select count(*)::int from auth.sessions where user_id = '95959595-9595-9595-9595-959595959502'),
    1,
    'no other Account is signed out'
);

-- A transcript that turns up during the grace period -- the cloud path finishing late, or the
-- on-device outbox draining from a token still valid -- is erased on arrival.
insert into voice_entry_transcript (account_id, transcript)
values ('95959595-9595-9595-9595-959595959501', 'Arrived late');
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'a transcript the transcription function stores during the grace period is not kept'
);

set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select lives_ok(
    $$ select save_offline_voice_entry_transcript(gen_random_uuid(), 'Queued offline', now()) $$,
    'an offline transcript drained during the grace period is accepted, so the device forgets it'
);
reset role;
select is(
    (select count(*)::int from voice_entry_transcript where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'but not kept'
);
set role authenticated;

-- ---------------------------------------------------------------------------------------------
-- The grace period: inert, as Quarantine is, but everything it owns keeps working
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ select save_entry(gen_random_uuid(), '95959595-9595-9595-9595-959595959511'::uuid, 'New', null, '[]'::jsonb) $$,
    'CT016', 'this Account is being deleted', 'it cannot add an Entry to its own List'
);
select throws_ok(
    $$ select update_entry('95959595-9595-9595-9595-959595959520'::uuid, 'Changed', null, '{}'::uuid[], '[]'::jsonb) $$,
    'CT016', 'this Account is being deleted', 'nor change one'
);
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '95959595-9595-9595-9595-959595959512'::uuid, 'Elsewhere', null, '[]'::jsonb) $$,
    'CT016', 'this Account is being deleted', 'nor add one to a List it holds an edit grant on'
);
select throws_ok(
    $$ update list set visibility = 'public' where id = '95959595-9595-9595-9595-959595959511' $$,
    'CT016', 'this Account is being deleted', 'it cannot Share a List'
);
select throws_ok(
    $$ select create_grant_link('95959595-9595-9595-9595-959595959511'::uuid, 'view') $$,
    'CT016', 'this Account is being deleted', 'nor grant Permission'
);
select throws_ok(
    $$ select create_list(gen_random_uuid(), 'Another', '', null, 'private', true, false, '[]'::jsonb) $$,
    'CT016', 'this Account is being deleted', 'nor create a List'
);
select throws_ok(
    $$ update profile set bio = 'Changed my mind' where account_id = '95959595-9595-9595-9595-959595959501' $$,
    'CT016', 'this Account is being deleted', 'nor edit its Profile'
);

select is(
    (select count(*)::int from list where account_id = '95959595-9595-9595-9595-959595959501'),
    2,
    'it still reads its own Lists'
);
select is(
    (select count(*)::int from voice_entry_transcript),
    0,
    'and has no transcripts left to read'
);

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959502","role":"authenticated"}';
select lives_ok(
    $$ select save_entry('95959595-9595-9595-9595-959595959521'::uuid, '95959595-9595-9595-9595-959595959510'::uuid, 'Grant-holder adds', null, '[]'::jsonb) $$,
    'an edit grant-holder keeps writing to its List'
);

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959503","role":"authenticated"}';
select is(
    (select count(*)::int from list where id = '95959595-9595-9595-9595-959595959510'),
    1,
    'a Watcher still sees its Public List'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select ok(
    open_share_link((select value from remembered where key = 'l1_token')) is not null,
    'its Share Link still opens'
);
select is(
    jsonb_array_length(load_profile((select value from remembered where key = 'handle')) -> 'lists'),
    1,
    'its Profile still shows its Public List'
);

-- ---------------------------------------------------------------------------------------------
-- Returning: signing in again before the window closes cancels the deletion
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959504","role":"authenticated"}';
select create_list('95959595-9595-9595-9595-959595959513'::uuid, 'Kept', '', null, 'private', true, false, '[]'::jsonb);
select request_account_deletion();
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '95959595-9595-9595-9595-959595959513'::uuid, 'Before', null, '[]'::jsonb) $$,
    'CT016', 'this Account is being deleted', 'the returning Account is inert until it signs in'
);

reset role;
-- What GoTrue writes on a sign-in, by any method, on any device.
insert into auth.sessions (id, user_id)
values ('95959595-9595-9595-9595-959595959584', '95959595-9595-9595-9595-959595959504');
set role authenticated;

select lives_ok(
    $$ select save_entry(gen_random_uuid(), '95959595-9595-9595-9595-959595959513'::uuid, 'After', null, '[]'::jsonb) $$,
    'signing in again cancels the deletion, and the Account writes again'
);

reset role;
select is(
    (select count(*)::int from account_deletion where account_id = '95959595-9595-9595-9595-959595959504'),
    0,
    'nothing is left pending for it'
);

-- ---------------------------------------------------------------------------------------------
-- Always available: a Quarantined Account may still ask
-- ---------------------------------------------------------------------------------------------

select quarantine_account('95959595-9595-9595-9595-959595959505', 'harassment');
set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959505","role":"authenticated"}';
select lives_ok(
    $$ select request_account_deletion() $$,
    'a Quarantined Account can still request deletion'
);
reset role;
reset request.jwt.claims;

-- ---------------------------------------------------------------------------------------------
-- The window closes
-- ---------------------------------------------------------------------------------------------

update account_deletion set requested_at = now() - interval '30 days 1 minute'
where account_id = '95959595-9595-9595-9595-959595959501';
update account_deletion set requested_at = now() - interval '29 days'
where account_id = '95959595-9595-9595-9595-959595959505';

select lives_ok($$ select sweep_account_deletions() $$, 'the sweep runs');

select is(
    (select count(*)::int from list where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'every List the Account owned is deleted outright'
);
select is(
    (select count(*)::int from entry where list_id = '95959595-9595-9595-9595-959595959510'),
    0,
    'its Entries go with them, including one a grant-holder added'
);
select is(
    (select count(*)::int from list_grant where list_id = '95959595-9595-9595-9595-959595959510'),
    0,
    'the grant on it goes too: nobody inherits the List'
);
select is(
    (select count(*)::int from share_link where list_id = '95959595-9595-9595-9595-959595959510'),
    0,
    'and its Share Link'
);
select is(
    (select count(*)::int from watch
     where list_id = '95959595-9595-9595-9595-959595959510' and account_id = '95959595-9595-9595-9595-959595959503'),
    1,
    'a Watcher keeps a dead tile'
);
select is(
    (select count(*)::int from entry where id = '95959595-9595-9595-9595-959595959522' and deleted_at is null),
    1,
    'an Entry it added to another Account''s List is untouched'
);
select is(
    (select count(*)::int from list_grant where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'the grants it held are gone'
);
select is(
    (select count(*)::int from profile where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'its Profile is gone'
);
select is(
    (select count(*)::int from app_store_subscription where account_id = '95959595-9595-9595-9595-959595959501'),
    0,
    'its App Store subscription is forgotten: a late notification has nothing to reconcile against'
);
select is(
    (select count(*)::int from auth.users where id = '95959595-9595-9595-9595-959595959501'),
    0,
    'and so is the Account itself'
);

select is(
    (select count(*)::int from list where account_id = '95959595-9595-9595-9595-959595959502'),
    1,
    'another Account''s Lists are untouched'
);
select is(
    (select count(*)::int from auth.users where id = '95959595-9595-9595-9595-959595959505'),
    1,
    'an Account whose window hasn''t closed is not deleted'
);
select is(
    (select count(*)::int from account_deletion where account_id = '95959595-9595-9595-9595-959595959505'),
    1,
    'and is still pending'
);

-- ---------------------------------------------------------------------------------------------
-- What runs the sweep, and what can't outlive an Account
-- ---------------------------------------------------------------------------------------------

select is(
    (select command from cron.job where jobname = 'sweep-account-deletions'),
    'select public.sweep_account_deletions()',
    'pg_cron runs the sweep'
);
select ok(
    (select active from cron.job where jobname = 'sweep-account-deletions'),
    'and the job is active'
);

-- Whatever links a row to an Account -- `app_store_subscription`, keyed by the Account its
-- `appAccountToken` names (#92), included -- goes with the Account, so nothing is left to
-- reconcile a late App Store notification against (ADR-0007).
select is(
    (
        select array_agg(c.conrelid::regclass::text order by c.conrelid::regclass::text)
        from pg_constraint c
        where c.contype = 'f'
          and c.confrelid = 'auth.users'::regclass
          and c.connamespace = 'public'::regnamespace
          and c.confdeltype not in ('c', 'n')
    ),
    null,
    'every reference to an Account is deleted or cleared with it'
);

select * from finish();
rollback;
