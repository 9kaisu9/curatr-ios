-- #63's RLS migration left `list`, `field` and `field_option` with row-level security enabled and
-- no policies at all -- reachable only by `service_role`/direct SQL -- explicitly until this
-- ticket's real write path existed to design them. It does now, so here they are.
--
-- Owner-only, still: Sharing (#87/#88) hasn't shipped, so there is no grant-holder path in this RLS
-- either. A List's own `account_id` remains the sole test, reached through #63's `owns_list`
-- security-definer helper (needed because a policy's own subquery against `list` runs as the
-- invoking role).
--
-- No DELETE policy on `list` or `field`: neither is ever hard-deleted by the client. A Field
-- soft-deletes (ADR-0002), and a List is only ever removed by Account Deletion (#95/ADR-0007),
-- which is not a client operation. `field_option` is the exception -- an Option that was never in
-- use, and the live twin a restore absorbs, are both removed outright -- so it gets one, as does
-- `field_value` for the rows a restore-merge dedupes away.

-- The `owns_list` counterpart for a Field's own table, so `field_option`'s policies can reach the
-- owning Account through `field`. Security definer for the same reason `owns_list` is.
create or replace function owns_field(target_field_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from field
        join list on list.id = field.list_id
        where field.id = target_field_id
          and list.account_id = auth.uid()
    );
$$;

create policy list_select_own on list
    for select
    using (account_id = auth.uid());

create policy list_insert_own on list
    for insert
    with check (account_id = auth.uid());

create policy list_update_own on list
    for update
    using (account_id = auth.uid())
    with check (account_id = auth.uid());

create policy field_select_own on field
    for select
    using (owns_list(list_id));

create policy field_insert_own on field
    for insert
    with check (owns_list(list_id));

create policy field_update_own on field
    for update
    using (owns_list(list_id))
    with check (owns_list(list_id));

create policy field_option_select_own on field_option
    for select
    using (owns_field(field_id));

create policy field_option_insert_own on field_option
    for insert
    with check (owns_field(field_id));

create policy field_option_update_own on field_option
    for update
    using (owns_field(field_id))
    with check (owns_field(field_id));

create policy field_option_delete_own on field_option
    for delete
    using (owns_field(field_id));

create policy field_value_delete_own on field_value
    for delete
    using (owns_entry(entry_id));
