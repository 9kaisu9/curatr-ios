-- SQL-level test suite for #81: voice_entry_transcript is readable only by the Account that
-- authored it, not writable by a client directly (the transcription Edge Function writes as
-- service_role; #98's `save_offline_voice_entry_transcript` has its own suite), and erased with
-- the Account. Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql, per #63's precedent.
begin;
create extension if not exists pgtap;

select plan(8);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999911', 'authenticated', 'authenticated', 'author@test.local'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999912', 'authenticated', 'authenticated', 'stranger@test.local');

-- The Edge Function's own write path: service_role, which RLS bypasses.
insert into voice_entry_transcript (account_id, transcript)
values
    ('99999999-9999-9999-9999-999999999911', 'A cozy Italian place on Rye Lane.'),
    ('99999999-9999-9999-9999-999999999912', 'That ramen bar near the station.');

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999911","role":"authenticated"}';

select is(
    (select transcript from voice_entry_transcript),
    'A cozy Italian place on Rye Lane.',
    'an account reads back its own transcript, and only its own'
);

select is(
    (select count(*)::int from voice_entry_transcript
     where account_id = '99999999-9999-9999-9999-999999999912'),
    0,
    'an account cannot see another account''s transcript'
);

-- No insert, update, or delete policy exists at all: an authenticated client is not a writer here,
-- however it addresses the row.
select throws_ok(
    $$ insert into voice_entry_transcript (account_id, transcript)
       values ('99999999-9999-9999-9999-999999999911', 'typed by the client') $$,
    '42501',
    null,
    'an account cannot insert a transcript of its own'
);

select is_empty(
    $$ update voice_entry_transcript set transcript = 'rewritten' returning 1 $$,
    'an account cannot revise a stored transcript'
);

select is_empty(
    $$ delete from voice_entry_transcript returning 1 $$,
    'an account cannot delete a stored transcript itself'
);

select is(
    (select transcript from voice_entry_transcript),
    'A cozy Italian place on Rye Lane.',
    'the stored transcript is unchanged after the no-op update and delete attempts'
);

reset role;

-- Account Deletion erases transcripts by removing the auth user -- the cascade is the mechanism,
-- so it is worth asserting here rather than assuming.
delete from auth.users where id = '99999999-9999-9999-9999-999999999911';

select is(
    (select count(*)::int from voice_entry_transcript
     where account_id = '99999999-9999-9999-9999-999999999911'),
    0,
    'removing the account erases its transcripts'
);

select is(
    (select count(*)::int from voice_entry_transcript
     where account_id = '99999999-9999-9999-9999-999999999912'),
    1,
    'another account''s transcripts survive that deletion'
);

select * from finish();
rollback;
