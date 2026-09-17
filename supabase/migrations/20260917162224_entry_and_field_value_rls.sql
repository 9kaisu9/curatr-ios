-- Owner-only writes: Sharing/#15 doesn't exist yet, so there is no grant-holder write path
-- in this RLS at all (ADR-0005/#65's Out of Scope). A List's own account_id is the sole
-- test. `list`/`field`/`field_option` stay without RLS in this ticket -- they're only
-- ever written by direct SQL seeding until #38's real SchemaRepository ships.

alter table entry enable row level security;

create policy entry_select_own on entry
    for select
    using (
        exists (
            select 1 from list
            where list.id = entry.list_id
              and list.account_id = auth.uid()
        )
    );

create policy entry_insert_own on entry
    for insert
    with check (
        exists (
            select 1 from list
            where list.id = entry.list_id
              and list.account_id = auth.uid()
        )
    );

create policy entry_update_own on entry
    for update
    using (
        exists (
            select 1 from list
            where list.id = entry.list_id
              and list.account_id = auth.uid()
        )
    )
    with check (
        exists (
            select 1 from list
            where list.id = entry.list_id
              and list.account_id = auth.uid()
        )
    );

alter table field_value enable row level security;

create policy field_value_select_own on field_value
    for select
    using (
        exists (
            select 1
            from entry
            join list on list.id = entry.list_id
            where entry.id = field_value.entry_id
              and list.account_id = auth.uid()
        )
    );

create policy field_value_insert_own on field_value
    for insert
    with check (
        exists (
            select 1
            from entry
            join list on list.id = entry.list_id
            where entry.id = field_value.entry_id
              and list.account_id = auth.uid()
        )
    );

create policy field_value_update_own on field_value
    for update
    using (
        exists (
            select 1
            from entry
            join list on list.id = entry.list_id
            where entry.id = field_value.entry_id
              and list.account_id = auth.uid()
        )
    )
    with check (
        exists (
            select 1
            from entry
            join list on list.id = entry.list_id
            where entry.id = field_value.entry_id
              and list.account_id = auth.uid()
        )
    );
