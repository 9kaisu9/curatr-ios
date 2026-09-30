-- #81: the server-side home for a Voice Entry's transcript. #5 decided the recording itself is
-- never retained but its transcript is kept server-side "until the Account is removed by Account
-- Deletion" (CONTEXT.md's Voice Entry section); until now a transcript only ever lived in memory
-- for the life of the Add Entry screen, so Account Deletion had nothing to erase. This table is
-- that something.
--
-- Deliberately unrelated to `entry`: a transcript is kept whatever the extraction and confirmation
-- steps after it decide, including when the user abandons the Add Entry screen without saving an
-- Entry at all, so it cannot hang off a row that may never exist. It is keyed only to the
-- authoring Account.
--
-- `on delete cascade` is the backstop, not the whole story: Account Deletion (#95, unbuilt) runs a
-- 30-day grace period and only removes the auth user when the window closes, so the cascade alone
-- delivers "erased in 30 days". CONTEXT.md's Account Deletion section carves transcripts out of
-- exactly that window -- "they are erased immediately, not held for the window" -- which needs a
-- deletion path of its own, owned by #95. This table's job is to exist so that path has something
-- to erase; the cascade guarantees nothing outlives the Account either way.
--
-- Rows only ever come from the cloud transcription path. Voice Entry's on-device fallback
-- (`AppleOnDeviceTranscriber`, chosen only when the cloud call failed on connectivity) produces
-- its transcript with no server to send it to, so those transcripts still live and die in memory.
-- Persisting them means a durable on-device outbox that drains when connectivity returns, which is
-- its own piece of work rather than a line in this migration -- and, until it exists, there is
-- correspondingly nothing stored for Account Deletion to miss.
create table voice_entry_transcript (
    id uuid primary key default gen_random_uuid(),
    account_id uuid not null references auth.users (id) on delete cascade,
    transcript text not null,
    created_at timestamptz not null default now()
);

create index voice_entry_transcript_account_id_idx on voice_entry_transcript (account_id);

alter table voice_entry_transcript enable row level security;

-- The transcription Edge Function is the only writer, and it writes as service_role (which RLS
-- bypasses), so there is no insert, update, or delete policy here at all -- the same lock-down
-- `voice_entry_usage` has. An Account may read its own transcripts, and only its own: nothing in
-- the app does yet, but "scoped to the authoring Account" is the guarantee a stored transcript has
-- to carry from the moment it exists, not from the moment something first reads it.
create policy voice_entry_transcript_select_own on voice_entry_transcript
    for select
    using (account_id = auth.uid());
