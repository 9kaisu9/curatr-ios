-- #197's privacy surfaces (#194): a Voice Entry decision can change. Voice Entry runs on consent
-- (#184, #195), and consent must be as easy to withdraw as to give (GDPR Art. 7(3)); and "Not now"
-- has asked again on the next mic tap since the consent screen shipped, yet a second decision hit
-- the primary key, so an Account that once said "Not now" could never say yes.
--
-- `set_voice_entry_consent` records the decision, first or changed, and when it was made.
-- Clients still can't update the table directly, so every change goes through it.
--
-- Withdrawing stops new recordings being sent. Transcripts already kept stay until Account
-- Deletion, as the privacy policy says.

alter table voice_entry_consent
    add column decided_at timestamptz not null default now();

update voice_entry_consent set decided_at = created_at;

create or replace function set_voice_entry_consent(p_accepted boolean)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
    if auth.uid() is null then
        raise exception 'sign in first' using errcode = '42501';
    end if;

    insert into voice_entry_consent (account_id, accepted)
    values (auth.uid(), p_accepted)
    on conflict (account_id) do update
        set accepted = excluded.accepted, decided_at = now();
end;
$$;

revoke execute on function set_voice_entry_consent(boolean) from public, anon;
grant execute on function set_voice_entry_consent(boolean) to authenticated;
