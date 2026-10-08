-- #98: the second way into `voice_entry_transcript`. #81 only ever stored transcripts from the
-- cloud path, written by `transcribe-audio` as service_role; a transcript from Voice Entry's
-- on-device fallback (`AppleOnDeviceTranscriber`, chosen when the cloud call failed on
-- connectivity) has no server to reach at the moment it exists. The app now queues it durably on
-- the device and sends it here once connectivity returns.
--
-- A function rather than an insert policy, so the table stays exactly as #81 locked it down -- no
-- client writes at all -- and so the two things a drain needs are decided here, not trusted from
-- the client:
--
-- - The Account is always the caller's (`auth.uid()`), never a parameter.
-- - The id is the device's, minted when the transcript was queued, and a row with that id is
--   written at most once. A device that sent a transcript but was terminated before forgetting it
--   sends the same id again on its next drain, and that resend is a no-op rather than a duplicate.
--   An id that already belongs to another Account is the same no-op: nothing is overwritten.
--
-- `p_created_at` is when the device transcribed it, so a transcript drained days later is still
-- dated by when it was spoken, like one the cloud path stored on the spot. A date in the future is
-- no such thing, so it is taken as now.
create function save_offline_voice_entry_transcript(
    p_id uuid,
    p_transcript text,
    p_created_at timestamptz
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if auth.uid() is null then
        raise exception 'an offline transcript needs an Account to belong to'
            using errcode = '42501';
    end if;

    insert into voice_entry_transcript (id, account_id, transcript, created_at)
    values (p_id, auth.uid(), p_transcript, least(p_created_at, now()))
    on conflict (id) do nothing;
end;
$$;

revoke execute on function save_offline_voice_entry_transcript(uuid, text, timestamptz) from public, anon;
grant execute on function save_offline_voice_entry_transcript(uuid, text, timestamptz) to authenticated;
