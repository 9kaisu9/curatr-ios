-- #245: Describe a List. A List Proposal (CONTEXT.md) is free -- no Curatr Pro, no Voice Entry,
-- no Trial Grant -- but limited per Account per day, by a number in `app_config` that one UPDATE
-- changes with no release.
--
-- - `list_proposal_usage` counts each proposal the model answered: who and when, never what was
--   described or said. Like `voice_entry_usage`, it's locked to service_role.
-- - `list_proposals_left` is what `propose-list` and `transcribe-audio` read before calling out.
--   The day is UTC's.
-- - `voice_entry_consent.covers_list_proposals` tells an acceptance of the new, wider consent
--   wording from one of the old Voice Entry-only wording, so an Account that accepted the old one
--   is asked again the first time it describes a List.

alter table app_config add column list_proposal_daily_limit integer not null default 10;

create table list_proposal_usage (
    id uuid primary key default gen_random_uuid(),
    account_id uuid not null references auth.users (id) on delete cascade,
    created_at timestamptz not null default now()
);

create index list_proposal_usage_account_day_idx on list_proposal_usage (account_id, created_at);

alter table list_proposal_usage enable row level security;

create or replace function list_proposals_left(p_account_id uuid)
returns table (remaining integer, daily_limit integer)
language sql
stable
security definer
set search_path = public
as $$
    select
        greatest(config.list_proposal_daily_limit - (
            select count(*)::integer from list_proposal_usage
            where account_id = p_account_id
              and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc'
        ), 0),
        config.list_proposal_daily_limit
    from app_config config
    limit 1;
$$;

revoke execute on function list_proposals_left(uuid) from public, anon, authenticated;
grant execute on function list_proposals_left(uuid) to service_role;

-- Existing acceptances were of the old wording.
alter table voice_entry_consent
    add column covers_list_proposals boolean not null default false;

-- A second, defaulted parameter: an app build from before Describe a List still calls
-- `set_voice_entry_consent(p_accepted)` and so records the old wording.
drop function set_voice_entry_consent(boolean);

create function set_voice_entry_consent(
    p_accepted boolean,
    p_covers_list_proposals boolean default false
)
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

    insert into voice_entry_consent (account_id, accepted, covers_list_proposals)
    values (auth.uid(), p_accepted, p_covers_list_proposals)
    on conflict (account_id) do update
        set accepted = excluded.accepted,
            covers_list_proposals = excluded.covers_list_proposals,
            decided_at = now();
end;
$$;

revoke execute on function set_voice_entry_consent(boolean, boolean) from public, anon;
grant execute on function set_voice_entry_consent(boolean, boolean) to authenticated;
