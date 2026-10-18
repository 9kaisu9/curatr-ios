-- #136: a List can require a Place on every Entry, the way it can require a Rating. Requiring one
-- leaves Entries already recorded without a Place as they are (ADR-0002); one is asked for when
-- such an Entry is next edited, and no Entry is exempt for having been recorded before.
--
-- Unlike a required Rating, the server holds every writer to this, whatever the client sends: an
-- Entry can't be created without a Place in such a List, nor saved with its Place cleared.
--
-- New code: 'CT017' this List requires a Place on every Entry.

alter table list
    add column places_required boolean not null default false,
    add constraint list_places_required_needs_places check (places_enabled or not places_required);

-- ---------------------------------------------------------------------------------------------
-- The switch: create_list, save_schema, load_schema

-- As 20261018120000_place.sql defines it, plus `p_places_required`. Defaulted, so a client
-- predating it still creates a List -- one that doesn't require a Place. Requiring one in a List
-- without Places means nothing, so it's stored as not required.
drop function create_list(uuid, text, text, jsonb, text, boolean, boolean, jsonb, boolean);

create function create_list(
    p_list_id uuid,
    p_name text,
    p_description text,
    p_icon jsonb,
    p_visibility text,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb,
    p_places_enabled boolean default false,
    p_places_required boolean default false
)
returns void
language plpgsql
set search_path = public
as $$
begin
    if exists (select 1 from list where id = p_list_id) then
        return;
    end if;

    insert into list (
        id, account_id, name, description, icon, visibility, rating_enabled, rating_required,
        places_enabled, places_required
    )
    values (
        p_list_id, auth.uid(), p_name, p_description, p_icon, p_visibility::list_visibility,
        p_rating_enabled, p_rating_required, p_places_enabled, p_places_enabled and p_places_required
    )
    on conflict (id) do nothing;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- As 20261018120000_place.sql defines it, plus `p_places_required`. Null, the default, leaves it as
-- it is, so a client predating it can't stop requiring a Place by saving a Schema -- but switching
-- Places off always stops requiring them, whichever client does it.
drop function save_schema(uuid, boolean, boolean, jsonb, boolean);

create function save_schema(
    p_list_id uuid,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb,
    p_places_enabled boolean default null,
    p_places_required boolean default null
)
returns void
language plpgsql
set search_path = public
as $$
declare
    updated_id uuid;
begin
    update list
    set rating_enabled = p_rating_enabled,
        rating_required = p_rating_required,
        places_enabled = coalesce(p_places_enabled, places_enabled),
        places_required = coalesce(p_places_enabled, places_enabled)
            and coalesce(p_places_required, places_required),
        updated_at = now()
    where id = p_list_id
    returning id into updated_id;

    if updated_id is null then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- As 20261018120000_place.sql defines it, plus `places_required`.
create or replace function load_schema(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select load_schema_without_places(p_list_id) || (
        select jsonb_build_object(
            'places_enabled', places_enabled,
            'places_required', places_required
        )
        from list
        where id = p_list_id
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- An Entry's Place, when required

-- A trigger rather than a check in save_entry and update_entry, so it binds whatever path an Entry
-- is written by. On update it fires only when the Place is written: an edit that doesn't send one
-- (`update_entry`'s null `p_place`) leaves the Place, and so an Entry recorded without one, alone.
create function check_entry_place_required()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    if new.place_latitude is not null
       or not exists (select 1 from list where id = new.list_id and places_required) then
        return new;
    end if;

    raise exception 'List % requires a Place on every Entry', new.list_id using errcode = 'CT017';
end;
$$;

create trigger entry_place_required
    before insert or update of place_latitude on entry
    for each row
    execute function check_entry_place_required();
