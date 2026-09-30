-- The Schema write and read path, as three RPCs. Same reasoning as `save_entry` (#65): a Schema
-- save touches `list`, `field`, `field_option` and sometimes `field_value` together, and PostgREST
-- can only ever express one table per request -- so a half-applied Schema would otherwise be
-- reachable. All of these run as security invoker (the default), so the policies in the previous
-- migration apply exactly as they would to a direct client write; none of them grants a caller
-- anything it didn't already have.
--
-- 'CT002' is this family's SQLSTATE for "no such List for you" -- a List that doesn't exist and one
-- owned by another Account are deliberately the same answer, so a probe learns nothing from the
-- difference. 'CT003' is "a Field id in this Schema belongs to a different List" and 'CT004' "a
-- Field in this Schema has been deleted" — both client bugs rather than anything an owner can
-- cause. (`save_entry`'s cap rejection owns 'CT001'.)

-- The shape `p_fields` carries, for both `create_list` and `save_schema`:
--
--   [{"id": uuid, "name": text, "type": field_type, "is_required": bool, "position": int,
--     "lower_bound": numeric|null, "upper_bound": numeric|null,
--     "options": [{"id": uuid, "name": text, "retired": bool, "position": int}]}]
--
-- It is the whole Schema every time, not a diff: the client holds one `SchemaDraft` and saves it
-- entire, so this function reconciles what it was given against what is stored rather than being
-- told what changed. Everything below follows from that -- an id present is an upsert, an id absent
-- is a removal, and which *kind* of removal is decided here rather than by the client.
create or replace function apply_schema_fields(p_list_id uuid, p_fields jsonb)
returns void
language plpgsql
set search_path = public
as $$
declare
    dropped record;
    survivor_id uuid;
begin
    insert into field (id, list_id, type, name, position, is_required, lower_bound, upper_bound)
    select
        (f ->> 'id')::uuid,
        p_list_id,
        (f ->> 'type')::field_type,
        f ->> 'name',
        (f ->> 'position')::integer,
        (f ->> 'is_required')::boolean,
        (f ->> 'lower_bound')::numeric,
        (f ->> 'upper_bound')::numeric
    from jsonb_array_elements(p_fields) as f
    on conflict (id) do update set
        name = excluded.name,
        position = excluded.position,
        is_required = excluded.is_required,
        lower_bound = excluded.lower_bound,
        upper_bound = excluded.upper_bound,
        -- ADR-0002's Type lock, enforced here rather than trusted from the client. A Field that
        -- has ever been written to keeps its Type, with exactly one exception: Single-Select to
        -- Multi-Select, which moves no rows at all (`field_value` already stores one row per
        -- selected Option, so a Single-Select is a Multi-Select capped at one) and so can never
        -- cost an Entry anything. A Field with no values yet is free to change Type outright.
        --
        -- "Has values" must mean exactly what `load_schema`'s `has_values` means -- live Entries
        -- only, hence the join. The two disagreeing is worse than either rule on its own: the
        -- builder unlocks the Type picker from `has_values`, so a Field whose only values sit on
        -- soft-deleted Entries would offer the change, accept it, and have it discarded here with
        -- nothing reported. Silently keeping the old Type is only defensible while the client
        -- already knows the Field is locked and never offers the change in the first place.
        type = case
            when field.type = excluded.type then field.type
            when field.type = 'single_select' and excluded.type = 'multi_select' then excluded.type
            when not exists (
                select 1
                from field_value
                join entry on entry.id = field_value.entry_id
                where field_value.field_id = excluded.id and entry.deleted_at is null
            ) then excluded.type
            else field.type
        end;

    -- `on conflict (id) do update` deliberately leaves `list_id` alone — a Field never moves
    -- between Lists. That makes an id already belonging to a different List a silent disaster
    -- otherwise: the upsert would quietly update that other List's row and this List would simply
    -- end up without the Field, with nothing reported. A Field id is a primary key across the
    -- whole table, so this can only be a client bug or a collision, and either deserves saying so.
    if exists (
        select 1
        from jsonb_array_elements(p_fields) as f
        join field on field.id = (f ->> 'id')::uuid
        where field.list_id <> p_list_id
    ) then
        raise exception 'a Field in this Schema belongs to a different List'
            using errcode = 'CT003';
    end if;

    -- The same silence, one step along. A soft-deleted Field is never handed back by
    -- `load_schema`, and a Field has no in-product restore, so a draft naming one cannot have come
    -- from an honest edit -- a stale draft saved over a newer delete, most likely. The upsert
    -- above deliberately leaves `deleted_at` alone (clearing it would resurrect a Field the owner
    -- deleted), and `load_schema` filters it out, so without this the Field would be written and
    -- then vanish: a save that reports success and loses the owner's work with no error.
    if exists (
        select 1
        from jsonb_array_elements(p_fields) as f
        join field on field.id = (f ->> 'id')::uuid
        where field.deleted_at is not null
    ) then
        raise exception 'a Field in this Schema has been deleted'
            using errcode = 'CT004';
    end if;

    -- A Field the draft no longer carries was deleted in the builder. Soft-delete only: its
    -- `field_value` rows stay, and stay self-describing, because this row stays (ADR-0002).
    update field
    set deleted_at = now()
    where list_id = p_list_id
      and deleted_at is null
      and id not in (select (f ->> 'id')::uuid from jsonb_array_elements(p_fields) as f);

    insert into field_option (id, field_id, name, position, retired)
    select
        (o ->> 'id')::uuid,
        (f ->> 'id')::uuid,
        o ->> 'name',
        (o ->> 'position')::integer,
        (o ->> 'retired')::boolean
    from jsonb_array_elements(p_fields) as f,
         jsonb_array_elements(coalesce(f -> 'options', '[]'::jsonb)) as o
    on conflict (id) do update set
        name = excluded.name,
        position = excluded.position,
        retired = excluded.retired,
        -- An Option the draft carries is by definition not deleted. `load_schema` never hands out
        -- a deleted one, so this only ever reasserts what is already true -- but it says which
        -- state the draft is authoritative about.
        deleted_at = null;

    -- An Option the draft no longer carries is one of two things, and the difference is not
    -- something the client tells us -- it is visible from the stored rows.
    --
    --   * The live twin a restore absorbed. `SchemaDraft.restoreOption` un-retires an Option and,
    --     when a live Option has since taken its name, drops that twin from the draft. So: a
    --     dropped Option with a live, same-named survivor still in the draft. ADR-0002's
    --     "collision on restore is resolved by merging" -- the twin's Entries are repointed at the
    --     survivor, the Multi-Select case where one Entry holds both is deduped, and the twin goes.
    --   * An Option that was never in use, deleted outright in the builder (an in-use one retires
    --     instead, and stays in the draft). Nothing points at it, so it goes.
    --
    -- The `exists` check at the end is the backstop across both: whatever the client believed, an
    -- Option something still points at is retired rather than removed. `field_value.field_option_id`
    -- cascades on delete, so a wrong belief here would otherwise silently destroy Entry data.
    for dropped in
        select fo.id, fo.field_id, fo.name
        from field_option fo
        where fo.deleted_at is null
          and fo.field_id in (select (f ->> 'id')::uuid from jsonb_array_elements(p_fields) as f)
          and fo.id not in (
              select (o ->> 'id')::uuid
              from jsonb_array_elements(p_fields) as f,
                   jsonb_array_elements(coalesce(f -> 'options', '[]'::jsonb)) as o
          )
    loop
        -- Reset explicitly: `select ... into` leaves a variable untouched when it matches no row,
        -- so the previous iteration's survivor would otherwise carry over.
        survivor_id := null;
        select fo.id into survivor_id
        from field_option fo
        where fo.field_id = dropped.field_id
          and fo.id <> dropped.id
          and fo.deleted_at is null
          and not fo.retired
          and fo.name = dropped.name
        limit 1;

        if survivor_id is not null then
            delete from field_value dup
            where dup.field_option_id = dropped.id
              and exists (
                  select 1 from field_value keep
                  where keep.entry_id = dup.entry_id
                    and keep.field_option_id = survivor_id
              );

            update field_value
            set field_option_id = survivor_id
            where field_option_id = dropped.id;
        end if;

        if exists (select 1 from field_value where field_option_id = dropped.id) then
            update field_option set retired = true where id = dropped.id;
        else
            delete from field_option where id = dropped.id;
        end if;
    end loop;
end;
$$;

-- Brings a brand-new List into existence: its identity (ADR-0008) and its whole Schema, in one
-- transaction. `p_list_id` is client-minted, exactly as `save_entry`'s `p_entry_id` is, so a
-- retried create after a lost reply lands on the same row instead of a second List -- the `exists`
-- check short-circuits it. `account_id` comes from `auth.uid()` rather than a parameter: there is
-- no such thing as creating a List for someone else.
create or replace function create_list(
    p_list_id uuid,
    p_name text,
    p_description text,
    p_icon jsonb,
    p_visibility text,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb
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
        id, account_id, name, description, icon, visibility, rating_enabled, rating_required
    )
    values (
        p_list_id, auth.uid(), p_name, p_description, p_icon, p_visibility::list_visibility,
        p_rating_enabled, p_rating_required
    )
    on conflict (id) do nothing;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- Saves an existing List's Schema, and only its Schema: Name, description, icon and Visibility are
-- a separate concept on a separate path (ADR-0008), and this function must not touch them. Rating
-- is the odd one out -- it lives on the `list` row for want of anywhere else, but it is carried by
-- `SchemaDraft` and so belongs to this path.
create or replace function save_schema(
    p_list_id uuid,
    p_rating_enabled boolean,
    p_rating_required boolean,
    p_fields jsonb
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
        updated_at = now()
    where id = p_list_id
    returning id into updated_id;

    -- RLS makes another Account's List invisible rather than forbidden, so an unowned id updates
    -- nothing at all. Raising here is what turns that silence into a reported failure instead of a
    -- save that appears to succeed and persists nothing.
    if updated_id is null then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    perform apply_schema_fields(p_list_id, p_fields);
end;
$$;

-- The read side: a whole Schema in one round trip, including the three pieces of load-time-only
-- metadata the builder needs and cannot compute on-device -- `has_values` (does the Type lock
-- apply?), per-Option `in_use` (does this Option retire, or delete outright?) and `missing_count`
-- (how many Entries would be incomplete if this Field became Required?). All three are counted
-- over live Entries only: a soft-deleted Entry must not lock a Field's Type or keep an Option
-- alive.
--
-- Stable, not volatile, so Postgres knows it only reads.
create or replace function load_schema(p_list_id uuid)
returns jsonb
language plpgsql
stable
set search_path = public
as $$
declare
    result jsonb;
    live_entry_count integer;
begin
    select count(*) into live_entry_count
    from entry
    where list_id = p_list_id and deleted_at is null;

    select jsonb_build_object(
        'rating_enabled', l.rating_enabled,
        'rating_required', l.rating_required,
        'fields', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'id', f.id,
                    'name', f.name,
                    'type', f.type,
                    'is_required', f.is_required,
                    'position', f.position,
                    'lower_bound', f.lower_bound,
                    'upper_bound', f.upper_bound,
                    'has_values', exists (
                        select 1
                        from field_value fv
                        join entry e on e.id = fv.entry_id
                        where fv.field_id = f.id and e.deleted_at is null
                    ),
                    -- Entries with no value here at all. One Entry can hold several `field_value`
                    -- rows for one Multi-Select Field, hence `count(distinct entry_id)`.
                    'missing_count', live_entry_count - (
                        select count(distinct fv.entry_id)
                        from field_value fv
                        join entry e on e.id = fv.entry_id
                        where fv.field_id = f.id and e.deleted_at is null
                    ),
                    'options', coalesce((
                        select jsonb_agg(
                            jsonb_build_object(
                                'id', o.id,
                                'name', o.name,
                                'retired', o.retired,
                                'in_use', exists (
                                    select 1
                                    from field_value fv
                                    join entry e on e.id = fv.entry_id
                                    where fv.field_option_id = o.id and e.deleted_at is null
                                )
                            )
                            order by o.position
                        )
                        from field_option o
                        where o.field_id = f.id and o.deleted_at is null
                    ), '[]'::jsonb)
                )
                order by f.position
            )
            from field f
            where f.list_id = p_list_id and f.deleted_at is null
        ), '[]'::jsonb)
    )
    into result
    from list l
    where l.id = p_list_id;

    -- Null means the `list` select above matched nothing: no such List, or one this Account can't
    -- see. Deliberately indistinguishable -- see this migration's header on 'CT002'.
    if result is null then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    return result;
end;
$$;
