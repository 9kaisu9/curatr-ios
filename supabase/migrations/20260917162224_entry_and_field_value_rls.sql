-- Owner-only writes: Sharing/#15 doesn't exist yet, so there is no grant-holder write path
-- in this RLS at all (ADR-0005/#65's Out of Scope). A List's own account_id is the sole
-- test. `list`/`field`/`field_option` get RLS enabled with no policies below -- locked to
-- service_role/direct SQL, since they're only ever written by seeding until #38's real
-- SchemaRepository ships and designs their real write path.

alter table list enable row level security;
alter table field enable row level security;
alter table field_option enable row level security;

-- Security definer: once `list` above has RLS with no policies, a plain subquery against it
-- from inside another table's policy would run as the invoking role and see nothing. These
-- read as the definer instead, so the ownership check itself keeps working.
create or replace function owns_list(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1 from list
        where list.id = target_list_id
          and list.account_id = auth.uid()
    );
$$;

create or replace function owns_entry(target_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from entry
        join list on list.id = entry.list_id
        where entry.id = target_entry_id
          and list.account_id = auth.uid()
    );
$$;

alter table entry enable row level security;

create policy entry_select_own on entry
    for select
    using (owns_list(list_id));

create policy entry_insert_own on entry
    for insert
    with check (owns_list(list_id));

create policy entry_update_own on entry
    for update
    using (owns_list(list_id))
    with check (owns_list(list_id));

alter table field_value enable row level security;

create policy field_value_select_own on field_value
    for select
    using (owns_entry(entry_id));

create policy field_value_insert_own on field_value
    for insert
    with check (owns_entry(entry_id));

create policy field_value_update_own on field_value
    for update
    using (owns_entry(entry_id))
    with check (owns_entry(entry_id));
