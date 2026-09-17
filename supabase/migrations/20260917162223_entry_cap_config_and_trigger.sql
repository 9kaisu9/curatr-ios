-- The Entry ceiling per #7 ("caps live in data, not app code") and CONTEXT.md's Account
-- Entitlement: a single config row, not a hardcoded constant. Real per-Account Entitlement
-- rows are #7's own unbuilt follow-up; this global default is a placeholder until then.
create table app_config (
    id boolean primary key default true,
    entry_cap integer not null default 10000,
    constraint app_config_singleton check (id)
);

insert into app_config (id) values (true);

-- No policies: locked to service_role/direct SQL. No client should read or write the cap
-- directly -- check_entry_cap() below reads it as security definer.
alter table app_config enable row level security;

-- A rejected insert must surface to the client as something #65's SupabaseEntryRepository
-- can distinguish from a generic network/server failure. SQLSTATE 'CT001' (a Curatr-specific
-- class, not one of Postgres's reserved classes) plus this exact message are the contract
-- #65 maps onto EntryRepositoryError.entryCapReached.
create or replace function check_entry_cap()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    owner_id uuid;
    cap integer;
    current_count integer;
begin
    select account_id into owner_id from list where id = new.list_id;

    select entry_cap into cap from app_config limit 1;

    select count(*) into current_count
    from entry
    join list on list.id = entry.list_id
    where list.account_id = owner_id
      and entry.deleted_at is null;

    if current_count >= cap then
        raise exception 'entry_cap_reached' using errcode = 'CT001';
    end if;

    return new;
end;
$$;

create trigger entry_cap_before_insert
    before insert on entry
    for each row
    execute function check_entry_cap();
