-- #86's Photo: the `photo` table ADR-0001 always reserved (it called it `media`; CONTEXT.md retired
-- that name), the private Storage bucket holding the bytes, the policies tying each object to its
-- row, and the server-side purge that makes ADR-0006's "deleted means the bytes are gone" true.
--
-- The shape of the whole thing, since it spans several objects:
--
--   * A Photo is a `photo` row first and bytes second. The row is written with the Entry, in the
--     same transaction as `save_entry`/`update_entry`; the client uploads the bytes afterwards,
--     under the object name `<photo id>`. A failed upload therefore costs only that Photo -- the
--     Entry is already saved, the row says a Photo belongs there, and a retry re-sends the bytes
--     (CONTEXT.md, Photo). The opposite order would leave bytes with no row when the row write
--     failed, which is the one outcome ADR-0006 exists to rule out; a row with no bytes yet is
--     harmless.
--   * Storage's own RLS lets an object be read or written only while its row is live, in a live
--     Entry, in a List the caller can reach. So bytes can't land anywhere a row doesn't claim, and
--     an in-app signed URL can't be minted for a Photo the caller has lost access to.
--   * Removing a Photo, or soft-deleting its Entry, soft-deletes the row (ADR-0001's convention
--     still holds for rows) and a trigger on that transition deletes the object through the
--     Storage API. It fires server-side, after commit, whoever made the change and whether or not
--     their client is still connected -- client-initiated deletion would orphan bytes on a dropped
--     connection. A hard-deleted row (a List or Account deleted outright, cascading) fires it too.

create extension if not exists pg_net with schema extensions;

-- `id` is client-minted, like `entry.id`: it names the Storage object, so the client has to know
-- it before the upload, and a retried save lands on the same row. `field_id` null is the Entry's
-- Main Photo; otherwise it is a Photo Field's, ordered by `position` within that Field.
create table photo (
    id uuid primary key,
    entry_id uuid not null references entry (id) on delete cascade,
    field_id uuid references field (id) on delete cascade,
    position integer not null default 0,
    deleted_at timestamptz,
    created_at timestamptz not null default now()
);

create index photo_entry_id_live_idx on photo (entry_id) where deleted_at is null;

-- Owner-only, like `field_value`'s, and widened with them when Sharing (#88) adds edit grants. No
-- DELETE policy: a Photo leaves by soft delete, which is what fires the purge below.
alter table photo enable row level security;

create policy photo_select_own on photo
    for select
    using (owns_entry(entry_id));

create policy photo_insert_own on photo
    for insert
    with check (owns_entry(entry_id));

create policy photo_update_own on photo
    for update
    using (owns_entry(entry_id))
    with check (owns_entry(entry_id));

-- One Main Photo, and up to ten Photos per Photo Field (CONTEXT.md, Photo). Enforced on insert
-- whatever path the row arrives by, rather than trusted from the client's own cap. 'CT006'.
create or replace function check_photo_limit()
returns trigger
language plpgsql
set search_path = public
as $$
declare
    live_count integer;
    photo_limit integer := case when new.field_id is null then 1 else 10 end;
begin
    select count(*) into live_count
    from photo
    where entry_id = new.entry_id
      and field_id is not distinct from new.field_id
      and deleted_at is null;

    if live_count >= photo_limit then
        raise exception 'too many Photos for this % on Entry %',
            case when new.field_id is null then 'Main Photo' else 'Field' end, new.entry_id
            using errcode = 'CT006';
    end if;
    return new;
end;
$$;

create trigger photo_limit_before_insert
    before insert on photo
    for each row
    execute function check_photo_limit();

-- Every (Field, Entry) pair that holds something, whichever table holds it: `field_value` for every
-- Type but Photo, `photo` for Photo. What the Schema's "does this Field have values?" questions
-- (the Type lock and `missing_count`) must count, or a Photo Field full of Photos would look empty
-- and offer a Type change that strands them. Security invoker, so it shows only what the caller's
-- own policies on both tables let it see.
create view field_holding with (security_invoker = true) as
    select field_id, entry_id from field_value
    union all
    select field_id, entry_id from photo where field_id is not null and deleted_at is null;

-- ---------------------------------------------------------------------------------------------
-- Storage

-- Private: the only ways to the bytes are a signed URL or an authenticated download, both of which
-- go through the policies below (#23 -- a public bucket would make revocation false). The size
-- and type limits are a backstop, not tuning: the client always sends a JPEG downscaled to 1600px
-- at quality ~0.7, typically a few hundred KB, so an original from the camera can't land unnoticed.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photo', 'photo', false, 2097152, array['image/jpeg']);

-- The live `photo` row an object name refers to, if the name is a Photo id at all. Storage
-- object names are free text, so a name that isn't a uuid simply matches nothing rather than
-- failing the cast.
create or replace function photo_id_for_object(object_name text)
returns uuid
language sql
immutable
as $$
    select case
        when object_name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            then object_name::uuid
    end;
$$;

-- Whether the caller may see a Photo: its row is live, its Entry and Field (if any) are live, and
-- the caller can see the List -- exactly the Photos `entry_json` hands out, so a URL can't be minted
-- for one no screen would show. Security definer for the same reason as `owns_list` -- it is evaluated inside
-- Storage's policies, where the caller's own view of `photo`/`entry`/`list` isn't the question.
-- Owner-only today; Sharing (#87/#88) widens "can see the List", and with it this, in one place.
-- Losing access to a List therefore loses its Photos in the same instant: there is nothing else
-- to revoke.
create or replace function can_view_photo(object_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from photo p
        join entry e on e.id = p.entry_id
        join list l on l.id = e.list_id
        left join field f on f.id = p.field_id
        where p.id = photo_id_for_object(object_name)
          and p.deleted_at is null
          and e.deleted_at is null
          and (p.field_id is null or f.deleted_at is null)
          and l.account_id = auth.uid()
    );
$$;

-- Whether the caller may write a Photo's bytes. The same as viewing while only owners have access;
-- its own function because Sharing (#88) splits the two -- a view grant-holder sees Photos but
-- must not upload them -- and the Storage policies below shouldn't need rewriting when it does.
create or replace function can_write_photo(object_name text)
returns boolean
language sql
stable
set search_path = public
as $$
    select can_view_photo(object_name);
$$;

-- Reading covers both a signed URL (Storage checks this policy when minting it) and an
-- authenticated download. Insert and update together cover an upload and its retry, which
-- overwrites whatever a half-finished earlier attempt left. No delete policy: bytes are only ever
-- deleted by the purge below.
create policy photo_object_select on storage.objects
    for select
    to authenticated
    using (bucket_id = 'photo' and can_view_photo(name));

create policy photo_object_insert on storage.objects
    for insert
    to authenticated
    with check (bucket_id = 'photo' and can_write_photo(name));

create policy photo_object_update on storage.objects
    for update
    to authenticated
    using (bucket_id = 'photo' and can_write_photo(name))
    with check (bucket_id = 'photo' and can_write_photo(name));

-- For the unauthenticated `sign-photo-urls` Edge Function (#23): which of the given Photos sit in
-- a live Entry in a Public List, and so may be shown to someone with no Account. Callable by
-- service_role only -- the Edge Function decides who gets URLs, and nobody else should be able to
-- ask Postgres about other Accounts' Photos.
create or replace function public_photo_ids(p_photo_ids uuid[])
returns setof uuid
language sql
stable
set search_path = public
as $$
    select p.id
    from photo p
    join entry e on e.id = p.entry_id
    join list l on l.id = e.list_id
    left join field f on f.id = p.field_id
    where p.id = any(p_photo_ids)
      and p.deleted_at is null
      and e.deleted_at is null
      and (p.field_id is null or f.deleted_at is null)
      and l.visibility = 'public';
$$;

revoke execute on function public_photo_ids(uuid[]) from public, anon, authenticated;
grant execute on function public_photo_ids(uuid[]) to service_role;

-- ---------------------------------------------------------------------------------------------
-- Purge (ADR-0006)

-- Deletes one Photo's bytes through the Storage API -- the only way: `storage.objects` refuses a
-- direct SQL delete, and deleting its row would only hide the bytes, not remove them. pg_net sends
-- the request after the transaction commits, so a rolled-back removal deletes nothing.
--
-- Needs two Vault secrets, which differ per environment and so live outside migrations:
-- `project_url` (the API base URL as Postgres itself reaches it) and `service_role_key`. Local
-- `supabase/seed.sql` sets both; a deployed project needs them set once by hand. Missing either
-- fails the removal loudly rather than letting it succeed and leave the bytes behind.
create or replace function purge_photo_object()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
    base_url text;
    service_key text;
begin
    select decrypted_secret into base_url from vault.decrypted_secrets where name = 'project_url';
    select decrypted_secret into service_key from vault.decrypted_secrets where name = 'service_role_key';
    if base_url is null or service_key is null then
        raise exception 'Photo purge is not configured: set the project_url and service_role_key Vault secrets'
            using errcode = 'CT007';
    end if;

    perform net.http_delete(
        url := base_url || '/storage/v1/object/photo/' || old.id::text,
        headers := jsonb_build_object('Authorization', 'Bearer ' || service_key, 'apikey', service_key)
    );
    return null;
end;
$$;

-- A live Photo becoming deleted, and a live Photo's row going outright (a cascade from its List).
-- An already-deleted row was purged when it was deleted, so neither fires twice.
create trigger photo_purge_on_soft_delete
    after update of deleted_at on photo
    for each row
    when (old.deleted_at is null and new.deleted_at is not null)
    execute function purge_photo_object();

create trigger photo_purge_on_delete
    after delete on photo
    for each row
    when (old.deleted_at is null)
    execute function purge_photo_object();

-- ---------------------------------------------------------------------------------------------
-- Entry RPCs, now carrying Photos

-- `p_photos` is the Entry's Photos, each `{"id": uuid, "field_id": uuid|null, "position": int}`.
-- Only the rows: the bytes follow from the client. A Photo naming a Field that isn't a live Photo
-- Field of this List is dropped, as `update_entry` drops a value for a Field it doesn't cover --
-- only a client bug could send one.
--
-- Dropped and recreated rather than replaced, since the argument list grows and `create or
-- replace` would add an overload beside the old one.
drop function save_entry(uuid, uuid, text, numeric, jsonb);

-- See 20260928134815_save_entry_rpc.sql for the retry-safety reasoning, unchanged here.
create function save_entry(
    p_entry_id uuid,
    p_list_id uuid,
    p_name text,
    p_rating numeric,
    p_field_values jsonb,
    p_photos jsonb default '[]'::jsonb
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

drop function update_entry(uuid, text, numeric, uuid[], jsonb);

-- See 20261002120000_entry_edit_rpcs.sql for the Field-coverage reasoning, unchanged here.
--
-- `p_photos`, when given, is every Photo the edited Entry holds for its Main Photo and for each covered Field,
-- the same "whole picture, not a diff" `p_field_values` is. A live Photo there that the list no
-- longer names was removed: its row is soft-deleted, which purges its bytes. One it names that
-- isn't stored yet was added. Main Photo is always covered -- every edit carries it.
create function update_entry(
    p_entry_id uuid,
    p_name text,
    p_rating numeric,
    p_field_ids uuid[],
    p_field_values jsonb,
    p_photos jsonb default null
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

    -- A caller that says nothing about Photos (null, the default) leaves them as they are, rather
    -- than having said "none" -- so a client predating Photo can't remove them by omission.
    if p_photos is null then
        return;
    end if;

    -- Removals first, so a Photo swapped for another in a full Field frees its slot before the
    -- replacement's insert is counted against the limit.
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

    -- Only ids not stored anywhere yet: the limit trigger is BEFORE INSERT, which fires for every
    -- candidate row before ON CONFLICT is resolved (the same trap `save_entry`'s header describes),
    -- so re-offering existing Photos to an insert would count them against their own Field.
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

-- Soft-deletes an Entry, as before, and now every live Photo in it -- which purges their bytes
-- (ADR-0006), the one part of an Entry that doesn't survive its deletion. Retry-safe as before: a
-- second call finds no live Photos left to delete.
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

    update photo
    set deleted_at = now()
    where entry_id = p_entry_id and deleted_at is null;
end;
$$;

-- One Entry as `load_entries`/`load_recent_entries` return it, now with its live Photos: Main Photo
-- first (`field_id` null), then each Field's in order. A deleted Field's Photos are left out, as
-- its values are -- the rows and bytes stay, exactly as a deleted Field's values do (ADR-0002).
create or replace function entry_json(p_entry entry)
returns jsonb
language sql
stable
set search_path = public
as $$
    select jsonb_build_object(
        'id', p_entry.id,
        'name', p_entry.name,
        'rating', p_entry.rating,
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
            where fv.entry_id = p_entry.id
        ), '[]'::jsonb),
        'photos', coalesce((
            select jsonb_agg(
                jsonb_build_object('id', p.id, 'field_id', p.field_id, 'position', p.position)
                order by p.field_id nulls first, p.position, p.created_at
            )
            from photo p
            left join field f on f.id = p.field_id
            where p.entry_id = p_entry.id
              and p.deleted_at is null
              and (p.field_id is null or f.deleted_at is null)
        ), '[]'::jsonb)
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- Schema RPCs, counting Photos as values
--
-- `apply_schema_fields` and `load_schema` exactly as 20260930170200_schema_rpcs.sql defines them
-- (see there for every other comment), with one change each: "does this Field hold anything?"
-- reads `field_holding` rather than `field_value`, so a Photo Field's Photos lock its Type and
-- count toward `has_values`/`missing_count` like any other Field's values.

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
                from field_holding
                join entry on entry.id = field_holding.entry_id
                where field_holding.field_id = excluded.id and entry.deleted_at is null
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
                        from field_holding fv
                        join entry e on e.id = fv.entry_id
                        where fv.field_id = f.id and e.deleted_at is null
                    ),
                    -- Entries with no value here at all. One Entry can hold several `field_value`
                    -- rows for one Multi-Select Field, hence `count(distinct entry_id)`.
                    'missing_count', live_entry_count - (
                        select count(distinct fv.entry_id)
                        from field_holding fv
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
    -- see. Deliberately indistinguishable -- see 20260930170200_schema_rpcs.sql's header on 'CT002'.
    if result is null then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    return result;
end;
$$;