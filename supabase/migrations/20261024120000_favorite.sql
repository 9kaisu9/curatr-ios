-- #192: a Favorite, an Entry the List says matters. Per #178 the mark belongs to the Entry, not to
-- whoever is looking, so it is one column on `entry` that everyone who can see the List sees. There
-- is no Schema switch: every List supports Favorites, so `list` and the Schema RPCs don't change,
-- and unlike a Place the mark is never hidden.

alter table entry
    add column favorite boolean not null default false;

-- ---------------------------------------------------------------------------------------------
-- save_entry, update_entry

-- As 20261018120000_place.sql defines it, plus `p_favorite`. Wrapped rather than restated, the way
-- that migration wrapped `load_schema`. Defaulted, so a client predating Favorites still saves.
-- The mark is set only on the insert this call made: a retried save of an Entry that already exists
-- changes nothing, as the wrapped function promises.
alter function save_entry(uuid, uuid, text, numeric, jsonb, jsonb, jsonb)
    rename to save_entry_without_favorite;

create function save_entry(
    p_entry_id uuid,
    p_list_id uuid,
    p_name text,
    p_rating numeric,
    p_field_values jsonb,
    p_photos jsonb default '[]'::jsonb,
    p_place jsonb default null,
    p_favorite boolean default false
)
returns void
language plpgsql
set search_path = public
as $$
begin
    if exists (select 1 from entry where id = p_entry_id) then
        return;
    end if;

    perform save_entry_without_favorite(
        p_entry_id, p_list_id, p_name, p_rating, p_field_values, p_photos, p_place
    );

    if p_favorite then
        update entry set favorite = true where id = p_entry_id;
    end if;
end;
$$;

-- As 20261018120000_place.sql defines it, plus `p_favorite`: null, the default, leaves the mark as
-- it is, so a client predating Favorites can't clear one by omission (as with `p_place`). The
-- wrapped function runs first, so its refusal of an Entry the caller can't edit still raises.
alter function update_entry(uuid, text, numeric, uuid[], jsonb, jsonb, jsonb)
    rename to update_entry_without_favorite;

create function update_entry(
    p_entry_id uuid,
    p_name text,
    p_rating numeric,
    p_field_ids uuid[],
    p_field_values jsonb,
    p_photos jsonb default null,
    p_place jsonb default null,
    p_favorite boolean default null
)
returns void
language plpgsql
set search_path = public
as $$
begin
    perform update_entry_without_favorite(
        p_entry_id, p_name, p_rating, p_field_ids, p_field_values, p_photos, p_place
    );

    if p_favorite is not null then
        update entry set favorite = p_favorite where id = p_entry_id;
    end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- set_entry_favorite

-- The one-tap toggle while only viewing an Entry. It changes the mark and nothing else, and leaves
-- `updated_at` alone: #178 says the tap is not an edit, so it mustn't move the Entry up home's
-- Recent Entries, nor need the Entry's Fields to be valid. `update_entry` would do both, hence its
-- own RPC. Security invoker, so `entry_update`'s policy decides who may: the owner and edit
-- grant-holders. Anyone else, like a deleted Entry, gets `update_entry`'s 'CT005'.
create function set_entry_favorite(p_entry_id uuid, p_favorite boolean)
returns void
language plpgsql
set search_path = public
as $$
declare
    updated_id uuid;
begin
    update entry
    set favorite = p_favorite
    where id = p_entry_id and deleted_at is null
    returning id into updated_id;

    if updated_id is null then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- entry_json

-- As 20261018120000_place.sql defines it, plus `favorite`, wrapped the same way. Carried by every
-- reader of an Entry: `load_entries`, `load_recent_entries` and `shared_list_preview`.
alter function entry_json(entry) rename to entry_json_without_favorite;

create function entry_json(p_entry entry)
returns jsonb
language sql
stable
set search_path = public
as $$
    select entry_json_without_favorite(p_entry) || jsonb_build_object('favorite', p_entry.favorite);
$$;
