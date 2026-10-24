-- SQL-level test suite for #197's privacy surfaces: a Voice Entry decision can change, through
-- `set_voice_entry_consent` alone. "Not now" then "Allow" works, and so does withdrawing. Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per #63's
-- precedent.
begin;
create extension if not exists pgtap;

select plan(7);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '19419419-4194-1941-9419-419419419401', 'authenticated', 'authenticated', 'changes@consent.test'),
    ('00000000-0000-0000-0000-000000000000', '19419419-4194-1941-9419-419419419402', 'authenticated', 'authenticated', 'other@consent.test');

set role authenticated;
set request.jwt.claims to '{"sub":"19419419-4194-1941-9419-419419419401","role":"authenticated"}';

select lives_ok($$ select set_voice_entry_consent(false) $$, '"Not now" is recorded');
select lives_ok($$ select set_voice_entry_consent(true) $$, 'and a later "Allow" replaces it');
select is(
    (select accepted from voice_entry_consent where account_id = auth.uid()),
    true,
    'the newer decision is the one that counts'
);
select lives_ok($$ select set_voice_entry_consent(false) $$, 'consent can be withdrawn');
select is(
    (select count(*)::int from voice_entry_consent where account_id = auth.uid() and not accepted),
    1,
    'leaving one row, now declined'
);

set request.jwt.claims to '{"sub":"19419419-4194-1941-9419-419419419402","role":"authenticated"}';
select is(
    (select count(*)::int from voice_entry_consent where account_id = '19419419-4194-1941-9419-419419419401'),
    0,
    'nobody else sees it'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select set_voice_entry_consent(true) $$, '42501', null, 'signed out, there is nothing to decide');

select * from finish();
rollback;
