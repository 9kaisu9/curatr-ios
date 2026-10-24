-- SQL-level test suite for #66: RLS on voice_entry_consent, and that no client can revise a
-- decision directly (no update policy exists at all) -- changing one goes through
-- `set_voice_entry_consent`, voice_entry_consent_change.test.sql. Run with `supabase test db`. Fixtures are self-contained,
-- independent of supabase/seed.sql, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(9);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999902', 'authenticated', 'authenticated', 'other@test.local');

-- An account with no row yet reads back nothing -- "undecided", not "declined".
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select is(
    (select count(*)::int from voice_entry_consent where account_id = '99999999-9999-9999-9999-999999999901'),
    0,
    'an account with no decision yet has no row'
);

-- account_id defaults to auth.uid(), so a bare accepted/declined insert is enough.
select lives_ok(
    $$ insert into voice_entry_consent (accepted) values (true) $$,
    'an account can record its own first-ever decision'
);

select is(
    (select accepted from voice_entry_consent where account_id = '99999999-9999-9999-9999-999999999901'),
    true,
    'the recorded decision is readable back by its own account'
);

-- No update policy exists at all, so RLS filters a direct update to zero rows
-- (a silent no-op, not an error -- there's simply no USING clause an update could ever match).
select is_empty(
    $$ update voice_entry_consent set accepted = false
       where account_id = '99999999-9999-9999-9999-999999999901' returning 1 $$,
    'a decision cannot be revised directly -- no update policy exists'
);

select is(
    (select accepted from voice_entry_consent where account_id = '99999999-9999-9999-9999-999999999901'),
    true,
    'the decision is unchanged after the no-op update attempt'
);

reset role;

-- A different account cannot see or overwrite someone else's decision, and inserting a second
-- row under a different account_id fails RLS's with-check (not just the primary key).
set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999902","role":"authenticated"}';

select is(
    (select count(*)::int from voice_entry_consent where account_id = '99999999-9999-9999-9999-999999999901'),
    0,
    'a different account cannot see the owner''s decision'
);

select throws_ok(
    $$ insert into voice_entry_consent (account_id, accepted) values ('99999999-9999-9999-9999-999999999901', false) $$,
    '42501',
    null,
    'a different account cannot insert a decision under someone else''s account_id'
);

select lives_ok(
    $$ insert into voice_entry_consent (accepted) values (false) $$,
    'a different account can record its own decision independently'
);

select is(
    (select accepted from voice_entry_consent where account_id = '99999999-9999-9999-9999-999999999902'),
    false,
    'declining is recorded distinctly from accepting'
);

reset role;

select * from finish();
rollback;
