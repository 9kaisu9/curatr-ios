-- A List's Writing Style (#244): how Voice Entry words its Text Fields. Part of List identity beside
-- Visibility, not the Schema (ADR-0008), so `save_schema` never touches it. The owner-only update
-- policy on `list` already covers it, and an edit grant-holder can read it because `list_select`
-- lets them read the row, which their Voice Entries need. Every existing List takes the default,
-- which is today's behaviour.
create type writing_style as enum ('just_the_facts', 'written_up');

alter table list
    add column writing_style writing_style not null default 'just_the_facts';

-- As 20261018180000_place_required.sql defines it, plus `p_writing_style`. Defaulted, so a client
-- predating it still creates a List -- one on Just the facts.
drop function create_list(uuid, text, text, jsonb, text, boolean, boolean, jsonb, boolean, boolean);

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
    p_places_required boolean default false,
    p_writing_style text default 'just_the_facts'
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
        places_enabled, places_required, writing_style
    )
    values (
        p_list_id, auth.uid(), p_name, p_description, p_icon, p_visibility::list_visibility,
        p_rating_enabled, p_rating_required, p_places_enabled, p_places_enabled and p_places_required,
        p_writing_style::writing_style
    )
    on conflict (id) do nothing;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;
