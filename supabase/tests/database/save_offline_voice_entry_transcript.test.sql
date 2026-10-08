-- SQL-level test suite for #98: `save_offline_voice_entry_transcript` is how a transcript produced
-- by Voice Entry's on-device fallback reaches `voice_entry_transcript` once connectivity returns.
-- It is keyed to the calling Account, never a client-named one, and writes a given id at most once
-- however often a device retries it. Run with `supabase test db`.
begin;
create extension if not exists pgtap;

select plan(8);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999921', 'authenticated', 'authenticated', 'author@test.local'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999922', 'authenticated', 'authenticated', 'stranger@test.local');

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999921","role":"authenticated"}';

select lives_ok(
    $$ select save_offline_voice_entry_transcript(
           'aaaaaaaa-0000-0000-0000-000000000001', 'A cozy Italian place on Rye Lane.',
           '2026-10-01 12:00:00+00') $$,
    'an account saves a transcript queued offline'
);

select is(
    (select row(account_id, transcript, created_at)::text from voice_entry_transcript
     where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
    row('99999999-9999-9999-9999-999999999921'::uuid, 'A cozy Italian place on Rye Lane.',
        '2026-10-01 12:00:00+00'::timestamptz)::text,
    'it is stored against the calling account, dated when it was transcribed rather than when it drained'
);

select save_offline_voice_entry_transcript(
    'aaaaaaaa-0000-0000-0000-000000000002', 'From a phone whose clock runs fast.', now() + interval '1 year');

select is(
    (select created_at from voice_entry_transcript where id = 'aaaaaaaa-0000-0000-0000-000000000002'),
    now(),
    'a transcript is never dated in the future'
);

-- A device that sent a transcript but quit before forgetting it sends the same id again.
select lives_ok(
    $$ select save_offline_voice_entry_transcript(
           'aaaaaaaa-0000-0000-0000-000000000001', 'A cozy Italian place on Rye Lane.',
           '2026-10-01 12:00:00+00') $$,
    'sending the same transcript again is not an error'
);

select is(
    (select count(*)::int from voice_entry_transcript
     where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
    1,
    'a transcript sent twice is written once'
);

-- The stranger reuses the author's id: they neither overwrite the author's row nor gain one of
-- their own under it.
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999922","role":"authenticated"}';
select save_offline_voice_entry_transcript(
    'aaaaaaaa-0000-0000-0000-000000000001', 'rewritten by a stranger', now());

reset role;

select is(
    (select row(account_id, transcript)::text from voice_entry_transcript
     where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
    row('99999999-9999-9999-9999-999999999921'::uuid, 'A cozy Italian place on Rye Lane.')::text,
    'another account cannot rewrite a transcript by reusing its id'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select throws_ok(
    $$ select save_offline_voice_entry_transcript(gen_random_uuid(), 'no account', now()) $$,
    '42501',
    null,
    'without an account there is nothing to key a transcript to'
);

reset role;

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999921","role":"authenticated"}';

select throws_ok(
    $$ insert into voice_entry_transcript (account_id, transcript)
       values ('99999999-9999-9999-9999-999999999921', 'typed by the client') $$,
    '42501',
    null,
    'the table itself is still not writable by a client: the function is the only way in'
);

select * from finish();
rollback;
