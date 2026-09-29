-- #66's one-time Voice Entry consent decision, persisted against the Account (not the device) so
-- accepting or declining follows across every device and is asked at most once, per #18 item 6's
-- Apple Guideline 5.1.2(i) disclosure requirement. `account_id` defaults to auth.uid() so a client
-- insert never needs to supply (and RLS never needs to trust) a client-picked Account id. The
-- primary key doubles as the "decide once, never again" guarantee -- a decision is final, there's
-- no update path.
create table voice_entry_consent (
    account_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
    accepted boolean not null,
    created_at timestamptz not null default now()
);

alter table voice_entry_consent enable row level security;

create policy voice_entry_consent_select_own on voice_entry_consent
    for select
    using (account_id = auth.uid());

create policy voice_entry_consent_insert_own on voice_entry_consent
    for insert
    with check (account_id = auth.uid());
