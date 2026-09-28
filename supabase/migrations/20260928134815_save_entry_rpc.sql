-- #65's one Postgres RPC: the entry INSERT and every field_value INSERT for a typed Add Entry
-- save, in a single transaction, so a partial write (an Entry with only some of its Field values)
-- can never occur -- PostgREST alone can only ever express one table per request. Runs as
-- security invoker (the default), so entry_insert_own/field_value_insert_own RLS and the
-- entry_cap_before_insert trigger apply exactly as they do for a direct client insert; this
-- function adds no privilege a caller didn't already have.
--
-- Retry-safety: EntryDraft.id is minted on-device, so `p_entry_id` is stable across a retried
-- save after a lost reply. `on conflict (id) do nothing` makes the entry insert itself a no-op on
-- retry; `inserted_id is null` then short-circuits before touching field_value at all, since the
-- first (successful) attempt already committed both inserts together. A retry can therefore never
-- produce a duplicate Entry or duplicate field_value rows.
create or replace function save_entry(
    p_entry_id uuid,
    p_list_id uuid,
    p_name text,
    p_rating numeric,
    p_field_values jsonb
)
returns void
language plpgsql
set search_path = public
as $$
declare
    inserted_id uuid;
begin
    insert into entry (id, list_id, name, rating)
    values (p_entry_id, p_list_id, p_name, p_rating)
    on conflict (id) do nothing
    returning id into inserted_id;

    if inserted_id is null then
        return;
    end if;

    insert into field_value (
        entry_id, field_id, field_option_id, text_value, number_value, date_value, boolean_value
    )
    select
        p_entry_id,
        (item ->> 'field_id')::uuid,
        (item ->> 'field_option_id')::uuid,
        item ->> 'text_value',
        (item ->> 'number_value')::numeric,
        (item ->> 'date_value')::date,
        (item ->> 'boolean_value')::boolean
    from jsonb_array_elements(p_field_values) as item;
end;
$$;
