-- #67's Voice Entry allowance: the Trial Grant dimension of #7's Entitlement decision. Real
-- per-Account Entitlement rows (a monthly paid allowance on top of the Trial Grant) are #7's own
-- unbuilt follow-up -- there is no subscription mechanism yet -- so this migration ships only the
-- one dimension that exists today: every Account gets a fixed, one-time Trial Grant, tracked by a
-- ledger rather than a maintained counter (#7: "a maintained counter is faster and drifts").
--
-- The cap lives in data, alongside entry_cap, per #7 ("caps live in data, on the Entitlement row,
-- never in app code").
alter table app_config add column voice_entry_trial_grant integer not null default 20;

-- One row per successful extraction charged to an Account -- #5's metering unit ("one Voice Entry
-- is counted when the extraction call succeeds"). Never written for a quota-exhausted rejection or
-- a genuine extraction failure, per #67's acceptance criteria. Locked to service_role like
-- app_config: the extraction Edge Function is the only writer and the only reader, so no RLS
-- policy is needed for either authenticated or anon.
create table voice_entry_usage (
    id uuid primary key default gen_random_uuid(),
    account_id uuid not null references auth.users (id) on delete cascade,
    created_at timestamptz not null default now()
);

create index voice_entry_usage_account_id_idx on voice_entry_usage (account_id);

alter table voice_entry_usage enable row level security;
