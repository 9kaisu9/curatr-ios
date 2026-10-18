-- #134: a Place, where an Entry happened. Per ADR-0010 it belongs to the Entry, the way a Rating
-- does, not to a Field: four columns on `entry` hold the snapshot taken when it was picked, and the
-- List's Schema carries only whether Places are used at all (`list.places_enabled`).
--
-- A Place always has its point; its name and address are each optional (a spot taken from where
-- the phone stands has no name, and one whose address couldn't be looked up is just a point). The
-- checks below are what the server holds every writer to, whatever the client sends.

alter table list
    add column places_enabled boolean not null default false;

alter table entry
    add column place_latitude double precision,
    add column place_longitude double precision,
    add column place_name text,
    add column place_address text,
    add constraint entry_place_point check ((place_latitude is null) = (place_longitude is null)),
    add constraint entry_place_parts_need_point check (
        place_latitude is not null or (place_name is null and place_address is null)
    ),
    add constraint entry_place_latitude check (place_latitude between -90 and 90),
    add constraint entry_place_longitude check (place_longitude between -180 and 180),
    add constraint entry_place_name_length check (length(place_name) between 1 and 200),
    add constraint entry_place_address_length check (length(place_address) between 1 and 500);

-- ---------------------------------------------------------------------------------------------
-- The switch: create_list, save_schema, load_schema

-- As 20260930170200_schema_rpcs.sql defines it, plus `p_places_enabled`. Defaulted, so a client
-- predating Place still creates a List -- one without Places, the default for every new List.
drop function create_list(uuid, text, text, jsonb, text, boolean, boolean, jsonb);

create function create_list(
    p_list_id uuid,
    p_name text,
    p_description text,
    p_icon jsonb,
    p_visibility text,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb,
    p_places_enabled boolean default false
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
        places_enabled
    )
    values (
        p_list_id, auth.uid(), p_name, p_description, p_icon, p_visibility::list_visibility,
        p_rating_enabled, p_rating_required, p_places_enabled
    )
    on conflict (id) do nothing;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- As 20260930170200_schema_rpcs.sql defines it, plus `p_places_enabled`, which like Rating lives on
-- the `list` row but belongs to the Schema. Null, the default, leaves it as it is, so a client
-- predating Place can't switch Places off by saving a Schema.
drop function save_schema(uuid, boolean, boolean, jsonb);

create function save_schema(
    p_list_id uuid,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb,
    p_places_enabled boolean default null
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
        updated_at = now()
    where id = p_list_id
    returning id into updated_id;

    if updated_id is null then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- `load_schema` is redefined in full by 20261002160000_photo.sql; rather than restate it, wrap it:
-- the same object plus `places_enabled`. Renamed out of the way first so the wrapper keeps the
-- public name every caller (the app, `shared_list_preview`) already uses. The wrapped function
-- runs first and unconditionally, so its refusal of a List the caller can't see still raises.
alter function load_schema(uuid) rename to load_schema_without_places;

create function load_schema(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select load_schema_without_places(p_list_id) || jsonb_build_object(
        'places_enabled', (select places_enabled from list where id = p_list_id)
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- An Entry's Place: save_entry, update_entry, entry_json

-- Whether a List has Places switched on: what decides whether an Entry's Place is written or shown.
create function list_uses_places(p_list_id uuid)
returns boolean
language sql
stable
set search_path = public
as $$
    select exists (select 1 from list where id = p_list_id and places_enabled);
$$;

-- A Place as the client sends it -- `{"latitude", "longitude", "name"?, "address"?}` -- or `{}`
-- for none. The columns' own checks judge what arrives; this only unpacks it.
create function place_from_json(p_place jsonb)
returns table (latitude double precision, longitude double precision, name text, address text)
language sql
immutable
as $$
    select
        (p_place ->> 'latitude')::double precision,
        (p_place ->> 'longitude')::double precision,
        p_place ->> 'name',
        p_place ->> 'address';
$$;

-- As 20261002160000_photo.sql defines it, plus `p_place`. A Place sent to a List that doesn't use
-- Places is dropped, the way a value for a Field the List doesn't have is.
drop function save_entry(uuid, uuid, text, numeric, jsonb, jsonb);

create function save_entry(
    p_entry_id uuid,
    p_list_id uuid,
    p_name text,
    p_rating numeric,
    p_field_values jsonb,
    p_photos jsonb default '[]'::jsonb,
    p_place jsonb default null
)
returns void
language plpgsql
set search_path = public
as $$
declare
    inserted_id uuid;
    place record;
begin
    if exists (select 1 from entry where id = p_entry_id) then
        return;
    end if;

    select * into place
    from place_from_json(
        case when list_uses_places(p_list_id) then p_place end
    );

    insert into entry (
        id, list_id, name, rating, place_latitude, place_longitude, place_name, place_address
    )
    values (
        p_entry_id, p_list_id, p_name, p_rating, place.latitude, place.longitude, place.name,
        place.address
    )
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

    insert into photo (id, entry_id, field_id, position)
    select (item ->> 'id')::uuid, p_entry_id, (item ->> 'field_id')::uuid, (item ->> 'position')::integer
    from jsonb_array_elements(p_photos) as item
    where item ->> 'field_id' is null
       or exists (
           select 1 from field f
           where f.id = (item ->> 'field_id')::uuid
             and f.list_id = p_list_id
             and f.type = 'photo'
             and f.deleted_at is null
       );
end;
$$;

-- As 20261002160000_photo.sql defines it, plus `p_place`: null, the default, leaves the Place as
-- it is (so a client predating Place can't clear one by omission, as with `p_photos`); `{}` clears
-- it; anything else replaces the whole snapshot. On a List with Places off it is never touched:
-- the editor couldn't see it, so nothing they sent can have meant to change it.
drop function update_entry(uuid, text, numeric, uuid[], jsonb, jsonb);

create function update_entry(
    p_entry_id uuid,
    p_name text,
    p_rating numeric,
    p_field_ids uuid[],
    p_field_values jsonb,
    p_photos jsonb default null,
    p_place jsonb default null
)
returns void
language plpgsql
set search_path = public
as $$
declare
    entry_list_id uuid;
    covered_field_ids uuid[];
    place record;
begin
    update entry
    set name = p_name,
        rating = p_rating,
        updated_at = now()
    where id = p_entry_id and deleted_at is null
    returning list_id into entry_list_id;

    if entry_list_id is null then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;

    if p_place is not null and list_uses_places(entry_list_id) then
        select * into place from place_from_json(p_place);

        update entry
        set place_latitude = place.latitude,
            place_longitude = place.longitude,
            place_name = place.name,
            place_address = place.address
        where id = p_entry_id;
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

    if p_photos is null then
        return;
    end if;

    update photo
    set deleted_at = now()
    where entry_id = p_entry_id
      and deleted_at is null
      and (field_id is null or field_id = any(covered_field_ids))
      and id not in (select (item ->> 'id')::uuid from jsonb_array_elements(p_photos) as item);

    update photo
    set position = (item ->> 'position')::integer
    from jsonb_array_elements(p_photos) as item
    where photo.id = (item ->> 'id')::uuid
      and photo.entry_id = p_entry_id
      and photo.deleted_at is null
      and (photo.field_id is null or photo.field_id = any(covered_field_ids));

    insert into photo (id, entry_id, field_id, position)
    select (item ->> 'id')::uuid, p_entry_id, (item ->> 'field_id')::uuid, (item ->> 'position')::integer
    from jsonb_array_elements(p_photos) as item
    where not exists (select 1 from photo where photo.id = (item ->> 'id')::uuid)
      and (
          item ->> 'field_id' is null
          or (item ->> 'field_id')::uuid = any(covered_field_ids)
             and exists (
                 select 1 from field f where f.id = (item ->> 'field_id')::uuid and f.type = 'photo'
             )
      );
end;
$$;

-- `entry_json` is redefined in full by 20261002160000_photo.sql; wrapped the same way as
-- `load_schema`, adding `place`. Hidden -- not just left for the client to hide -- while the List
-- has Places off, since `shared_list_preview` hands this to anyone holding a Share Link: an owner
-- who switched Places off has said not to show them.
alter function entry_json(entry) rename to entry_json_without_place;

create function entry_json(p_entry entry)
returns jsonb
language sql
stable
set search_path = public
as $$
    select entry_json_without_place(p_entry) || jsonb_build_object(
        'place',
        case
            when p_entry.place_latitude is not null and list_uses_places(p_entry.list_id)
            then jsonb_build_object(
                'latitude', p_entry.place_latitude,
                'longitude', p_entry.place_longitude,
                'name', p_entry.place_name,
                'address', p_entry.place_address
            )
        end
    );
$$;
