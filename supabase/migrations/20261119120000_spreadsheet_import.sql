-- #250: Spreadsheet Export and Spreadsheet Import, for a List's owner with Curatr Pro.
--
-- Export is built in the app from what `load_entries` already returns the owner, so the server's
-- only part in it is the date each Entry was added. Import is the server's to enforce: it takes a
-- whole file's Entries in one call, and refuses it unless the caller owns the List and has Curatr
-- Pro (`account_is_subscribed()`, the one definition of "active", billing grace included). The
-- app's own checks are advisory.
--
-- New code: 'CT023', a Spreadsheet Import the caller may not make -- not the List's owner, or
-- without Curatr Pro. One answer for both, as 'CT002' is one answer for a List the caller can't
-- reach.

-- ---------------------------------------------------------------------------------------------
-- load_entries, with the date each Entry was added

-- As 20261024200100_intimate_image_report.sql defines it, plus `added_at` for the List's owner:
-- Spreadsheet Export's "Date added" column, and export is the owner's alone. Here rather than in
-- `entry_json`, and only for the owner, because the Share Link page and grant-link previews call
-- this too: when someone added an Entry -- when they were somewhere -- is theirs, not a visitor's.
create or replace function load_entries(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(
        jsonb_agg(
            entry_json(e) || case when owner.is_caller then jsonb_build_object('added_at', e.created_at) else '{}'::jsonb end
            order by e.created_at desc, e.id
        ),
        '[]'::jsonb
    )
    from entry e
    cross join (select owns_list(p_list_id) as is_caller) owner
    where e.list_id = p_list_id and e.deleted_at is null and not entry_hidden_from_caller(e.id);
$$;

-- ---------------------------------------------------------------------------------------------
-- spreadsheet_import_room

-- How many more Entries the List's owner may hold before the Entry ceiling (ADR-0005: the ceiling
-- is the owner's, across every List they own), so the app can refuse a file that won't fit before
-- saving anything. Raises 'CT023' unless the caller owns the List and has Curatr Pro: the room is
-- the owner's own business, never a grant-holder's (ADR-0005). Security definer, to read
-- `app_config` and `account_is_subscribed()`, neither of which a client may.
create or replace function spreadsheet_import_room(p_list_id uuid)
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    cap integer;
    held integer;
begin
    if auth.uid() is null
       or not owns_list(p_list_id)
       or not account_is_subscribed(auth.uid())
    then
        raise exception 'spreadsheet_import_not_allowed' using errcode = 'CT023';
    end if;

    select entry_cap into cap from app_config limit 1;

    select count(*) into held
    from entry
    join list on list.id = entry.list_id
    where list.account_id = auth.uid()
      and entry.deleted_at is null;

    return greatest(cap - held, 0);
end;
$$;

revoke execute on function spreadsheet_import_room(uuid) from public, anon;
grant execute on function spreadsheet_import_room(uuid) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- import_entries

-- A whole file's Entries, saved all or nothing: one call is one transaction, so a failure part-way
-- leaves nothing behind. Each element is what `save_entry` takes, keyed by its argument names
-- without `p_`: `entry_id`, `name`, `rating`, `field_values`, `place` and `favorite`. No Photos:
-- a CSV has none.
--
-- A file that would take the owner past the Entry ceiling is refused whole with 'CT001', the
-- ceiling's own code, before anything is written. Only Entries not already saved count, so a
-- retried call near the ceiling adds nothing rather than being refused; `check_entry_cap()` still holds each insert, so
-- two imports racing each other can't both squeeze past it. Each Entry goes through `save_entry`,
-- so it is held to exactly what a typed Entry is -- RLS, Quarantine, a required Place -- and a
-- retried call, after a lost reply, adds nothing twice. Importing charges no Voice Entry, and the
-- date added is now.
--
-- Security invoker: `save_entry`'s RLS applies in the caller's name. The owner and Curatr Pro
-- check is `spreadsheet_import_room()`'s.
create or replace function import_entries(p_list_id uuid, p_entries jsonb)
returns void
language plpgsql
set search_path = public
as $$
declare
    item jsonb;
    room integer;
    unsaved integer;
begin
    room := spreadsheet_import_room(p_list_id);

    select count(*) into unsaved
    from jsonb_array_elements(p_entries) as new_entry
    where not exists (select 1 from entry where id = (new_entry ->> 'entry_id')::uuid);

    if unsaved > room then
        raise exception 'entry_cap_reached' using errcode = 'CT001';
    end if;

    for item in select value from jsonb_array_elements(p_entries) loop
        perform save_entry(
            (item ->> 'entry_id')::uuid,
            p_list_id,
            item ->> 'name',
            (item ->> 'rating')::numeric,
            coalesce(item -> 'field_values', '[]'::jsonb),
            '[]'::jsonb,
            case when jsonb_typeof(item -> 'place') = 'object' then item -> 'place' end,
            coalesce((item ->> 'favorite')::boolean, false)
        );
    end loop;
end;
$$;

revoke execute on function import_entries(uuid, jsonb) from public, anon;
grant execute on function import_entries(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- undo_spreadsheet_import

-- Undo Import, from the result screen: removes exactly the Entries just imported, soft-deleted as
-- `delete_entry` does, and nothing else -- an id not in this List is ignored. Owner only, but not
-- Curatr Pro: a subscription lapsing in the seconds after an import mustn't keep its Entries
-- there. All or nothing, like the import.
create or replace function undo_spreadsheet_import(p_list_id uuid, p_entry_ids uuid[])
returns void
language plpgsql
set search_path = public
as $$
begin
    if not owns_list(p_list_id) then
        raise exception 'spreadsheet_import_not_allowed' using errcode = 'CT023';
    end if;

    update entry
    set deleted_at = coalesce(deleted_at, now())
    where list_id = p_list_id and id = any(p_entry_ids);
end;
$$;

revoke execute on function undo_spreadsheet_import(uuid, uuid[]) from public, anon;
grant execute on function undo_spreadsheet_import(uuid, uuid[]) to authenticated;
