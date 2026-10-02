-- #84's Entry read, edit and delete path, as three RPCs alongside #65's `save_entry`. All run as
-- security invoker (the default), so the `entry`/`field_value` policies apply exactly as they would
-- to a direct client call: none grants a caller anything it didn't already have. Owner-only today,
-- because those policies are -- an edit grant (#88) widens these by widening the policies, not by
-- touching these functions.
--
-- 'CT005' is "no such Entry for you": one that doesn't exist, one that's been deleted, and one in a
-- List this Account can't edit are deliberately the same answer, as 'CT002' is for Lists.

-- Every live Entry in a List, newest first, each with its values for the List's live Fields -- one
-- round trip for the Entry list, rather than an Entry query and a value query stitched on-device.
--
-- Each value carries its Field's *current* Type, which is what lets a Single-Select widened to
-- Multi-Select (ADR-0002) read back as Multi-Select with no row moved: the rows never knew which
-- one they were. A soft-deleted Field's values are left out entirely -- a deleted Field disappears
-- from every view (CONTEXT.md, Field). A retired Option's values are kept: an Entry holding one
-- still shows it.
--
-- RLS answers "which Entries may you see", so another Account's List simply comes back empty.
create or replace function load_entries(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(
        jsonb_agg(
            jsonb_build_object(
                'id', e.id,
                'name', e.name,
                'rating', e.rating,
                'values', coalesce((
                    select jsonb_agg(
                        jsonb_build_object(
                            'field_id', fv.field_id,
                            'type', f.type,
                            'field_option_id', fv.field_option_id,
                            'text_value', fv.text_value,
                            'number_value', fv.number_value,
                            'date_value', fv.date_value,
                            'boolean_value', fv.boolean_value
                        )
                        order by f.position, fo.position, fv.created_at
                    )
                    from field_value fv
                    join field f on f.id = fv.field_id and f.deleted_at is null
                    left join field_option fo on fo.id = fv.field_option_id
                    where fv.entry_id = e.id
                ), '[]'::jsonb)
            )
            order by e.created_at desc, e.id
        ),
        '[]'::jsonb
    )
    from entry e
    where e.list_id = p_list_id and e.deleted_at is null;
$$;

-- Saves an edit of an existing Entry, in one transaction for the same reason `save_entry` is one:
-- a half-applied edit (a new Name with the old values, or some Fields' values gone and their
-- replacements not yet written) must not be reachable.
--
-- `p_field_ids` is every Field the edit covered -- the whole Schema the client laid the draft out
-- against, including Fields it left or made empty -- and `p_field_values` the values it holds,
-- shaped exactly as `save_entry`'s. A covered Field's stored values are replaced outright; a Field
-- the edit didn't cover keeps whatever it holds. That is what keeps a stale draft (laid out before
-- a Field was added) from wiping a value it never knew about.
--
-- Only the Entry's own List's live Fields are touched. A draft laid out before one of its Fields
-- was deleted still saves -- the deleted Field's stored values stay exactly as they were, as every
-- deleted Field's do (ADR-0002) -- rather than failing the owner's edit over something they can't
-- see; and a Field id from another List, which only a client bug could send, writes nothing.
--
-- Bounds aren't checked here, as they aren't in `save_entry`: they are entry-time configuration,
-- not validation of stored values (ADR-0002), and an out-of-range value the edit didn't touch is
-- sent back unchanged.
create or replace function update_entry(
    p_entry_id uuid,
    p_name text,
    p_rating numeric,
    p_field_ids uuid[],
    p_field_values jsonb
)
returns void
language plpgsql
set search_path = public
as $$
declare
    entry_list_id uuid;
    covered_field_ids uuid[];
begin
    update entry
    set name = p_name,
        rating = p_rating,
        updated_at = now()
    where id = p_entry_id and deleted_at is null
    returning list_id into entry_list_id;

    -- RLS makes another Account's Entry invisible rather than forbidden, so an unowned id updates
    -- nothing at all; raising turns that silence into a reported failure.
    if entry_list_id is null then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;

    select coalesce(array_agg(id), '{}') into covered_field_ids
    from field
    where list_id = entry_list_id and deleted_at is null and id = any(p_field_ids);

    delete from field_value
    where entry_id = p_entry_id and field_id = any(covered_field_ids);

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
    from jsonb_array_elements(p_field_values) as item
    where (item ->> 'field_id')::uuid = any(covered_field_ids);
end;
$$;

-- Soft-deletes an Entry: it leaves every view and stops counting toward the Entry cap (whose
-- trigger already counts live Entries only), but the row and its values are kept. There is no
-- DELETE policy on `entry`, so a client can't hard-delete one; going through this RPC rather than
-- patching `deleted_at` directly keeps the timestamp server-side and gives Photo's hard delete
-- (below) one place to hook in.
--
-- Retry-safe: an Entry already deleted keeps its first `deleted_at` and succeeds again, so a delete
-- retried after a lost reply doesn't report a failure for something that worked. A Photo, once it
-- exists (#86), is the exception to "the row is kept" -- its bytes are hard-deleted (ADR-0006) --
-- and this is where that will hook in.
create or replace function delete_entry(p_entry_id uuid)
returns void
language plpgsql
set search_path = public
as $$
declare
    deleted_id uuid;
begin
    update entry
    set deleted_at = coalesce(deleted_at, now())
    where id = p_entry_id
    returning id into deleted_id;

    if deleted_id is null then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;
end;
$$;
