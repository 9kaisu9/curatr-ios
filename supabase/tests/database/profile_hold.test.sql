-- SQL-level test suite for a Profile hold: the operator's remedy for a Report on a Profile's own
-- content (#94). It clears the display name, bio and picture, can swap the Handle for a random one
-- that's never given out again, and keeps the Profile from being edited until it's lifted.
-- Quarantine keeps a Profile from being edited too. Run with `supabase test db`. Fixtures are
-- self-contained, independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 is the one held; 02 is Quarantined; 03 signs up after 01's Handle is retired, and
-- tries to pick it.
begin;
create extension if not exists pgtap;

select plan(23);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959501', 'authenticated', 'authenticated', 'held@profile-hold.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959502', 'authenticated', 'authenticated', 'quarantined@profile-hold.test'),
    ('00000000-0000-0000-0000-000000000000', '95959595-9595-9595-9595-959595959503', 'authenticated', 'authenticated', 'later@profile-hold.test');

set role authenticated;

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select ensure_profile('Slur Name');
select set_handle('slurname');
update profile set bio = 'Something offensive.' where account_id = auth.uid();

set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959502","role":"authenticated"}';
select ensure_profile('Quarantined One');

-- ---------------------------------------------------------------------------------------------
-- The operator holds a Profile
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;

select throws_ok(
    $$ update profile set handle = 'renamed' where account_id = '95959595-9595-9595-9595-959595959501' $$,
    'CT011', 'a Handle can''t be changed',
    'outside a hold, a Handle still can''t be changed, even by the operator'
);

select lives_ok(
    $$ select hold_profile('95959595-9595-9595-9595-959595959501', 'harassment', null, true) $$,
    'an operator can hold a Profile, replacing its Handle'
);
select results_eq(
    $$ select display_name, bio, picture_photo_id from profile where account_id = '95959595-9595-9595-9595-959595959501' $$,
    $$ values (null::text, null::text, null::uuid) $$,
    'its display name, bio and picture are cleared'
);
select matches(
    (select handle from profile where account_id = '95959595-9595-9595-9595-959595959501'),
    '^user_[a-z0-9]{10}$',
    'its Handle is a fresh random one'
);
select is(
    (select count(*)::int from retired_handle where handle = 'slurname'),
    1,
    'and the old Handle is retired'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok(
    $$ select load_profile('slurname') $$,
    'CT010', 'no such link',
    'the old /@handle is a dead link'
);
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select throws_ok(
    $$ select submit_web_profile_report('slurname', 'other', 'Gone?', '203.0.113.95') $$,
    'CT010', 'no such link',
    'and reports nothing'
);

set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959503","role":"authenticated"}';
select ensure_profile('Slur Name');
select throws_ok(
    $$ select set_handle('slurname') $$,
    'CT020', 'that Handle is taken',
    'a retired Handle is never given out again'
);

-- What the held Account sees and can't do.
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select throws_ok(
    $$ select set_handle('backagain') $$,
    'CT015', 'this Profile is held',
    'a held Profile can''t pick a new Handle'
);
select is(
    load_moderation_notices() -> 'profile_hold',
    '{"category": "harassment"}'::jsonb,
    'the Account is told its Profile is held, and the category'
);
select throws_ok(
    $$ update profile set display_name = 'Slur Name' where account_id = auth.uid() $$,
    'CT015', 'this Profile is held',
    'it cannot put its name back'
);
select throws_ok(
    $$ update profile set bio = 'Again.' where account_id = auth.uid() $$,
    'CT015', 'this Profile is held',
    'nor its bio'
);
select throws_ok(
    $$ update profile set picture_photo_id = gen_random_uuid() where account_id = auth.uid() $$,
    'CT015', 'this Profile is held',
    'nor set a picture'
);
select ok(
    (ensure_profile() ->> 'handle') ~ '^user_',
    'signing in again still works, answering the new Handle'
);

-- Holding it again just records the newer category, and can leave the Handle alone.
reset role;
reset request.jwt.claims;
create temp table before_rehold on commit drop as
    select handle from profile where account_id = '95959595-9595-9595-9595-959595959501';
select lives_ok(
    $$ select hold_profile('95959595-9595-9595-9595-959595959501', 'other') $$,
    'a held Profile can be held again'
);
select is(
    (select handle from profile where account_id = '95959595-9595-9595-9595-959595959501'),
    (select handle from before_rehold),
    'without replacing its Handle unless asked'
);
select is(
    (select category::text from profile_hold where account_id = '95959595-9595-9595-9595-959595959501'),
    'other',
    'recording the newer category'
);

-- Lifting the hold lets the Account edit again; the Handle stays the new one.
select lives_ok(
    $$ select lift_profile_hold('95959595-9595-9595-9595-959595959501') $$,
    'an operator can lift the hold'
);
set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959501","role":"authenticated"}';
select lives_ok(
    $$ update profile set display_name = 'A Better Name' where account_id = auth.uid() $$,
    'once lifted, the Account can edit its Profile again'
);
select is(load_moderation_notices() -> 'profile_hold', 'null'::jsonb, 'and is told nothing any more');

-- ---------------------------------------------------------------------------------------------
-- Quarantine keeps a Profile from being edited too
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;
select quarantine_account('95959595-9595-9595-9595-959595959502', 'harassment');

set role authenticated;
set request.jwt.claims to '{"sub":"95959595-9595-9595-9595-959595959502","role":"authenticated"}';
select throws_ok(
    $$ update profile set display_name = 'Something worse' where account_id = auth.uid() $$,
    'CT012', 'this Account is in Quarantine',
    'a Quarantined Account cannot edit its Profile'
);

-- ---------------------------------------------------------------------------------------------
-- No client role reaches any of it
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ select hold_profile('95959595-9595-9595-9595-959595959502', 'other') $$,
    '42501', null,
    'no Account can hold a Profile'
);
select throws_ok(
    $$ select * from retired_handle $$,
    '42501', null,
    'nor read the retired Handles'
);

select * from finish();
rollback;
