-- #65's one Postgres RPC: the entry INSERT and every field_value INSERT for a typed Add Entry
-- save, in a single transaction, so a partial write (an Entry with only some of its Field values)
-- can never occur -- PostgREST alone can only ever express one table per request. Runs as
-- security invoker (the default), so entry_insert_own/field_value_insert_own RLS and the
-- entry_cap_before_insert trigger apply exactly as they do for a direct client insert; this
-- function adds no privilege a caller didn't already have.
--
-- Retry-safety: EntryDraft.id is minted on-device, so `p_entry_id` is stable across a retried
-- save after a lost reply. The `exists` check below short-circuits a retry before it ever
-- attempts the entry insert at all -- deliberately, not just as an optimization:
-- entry_cap_before_insert (#63) is a BEFORE INSERT FOR EACH ROW trigger, and Postgres fires a
-- BEFORE ROW trigger for every candidate row before ON CONFLICT is resolved, whether or not the
-- row ends up inserted. A bare `on conflict (id) do nothing` therefore still runs the cap count on
-- a retry, and a retry landing exactly at the cap would spuriously raise entry_cap_reached for a
-- save that already succeeded. Checking existence first avoids ever reaching the trigger on that
-- (expected, sequential) retry path. `on conflict (id) do nothing returning id` stays underneath
-- as a safety net for the narrow concurrent-race case the `exists` check can't close (two calls
-- for the same never-yet-inserted id, arriving close enough together that both see `exists` as
-- false) -- a real duplicate Entry still can't result either way.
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
    if exists (select 1 from entry where id = p_entry_id) then
        return;
    end if;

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
