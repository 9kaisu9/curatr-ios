-- #105: a List icon that is a photo moves out of `list.icon` and into the `photo` Storage bucket,
-- held the way #86 holds an Entry's Photos. 20260930170000_list_field_and_option_columns.sql kept
-- the bytes inline as "a deliberate interim"; this ends it.
--
--   * `list.icon` becomes `{"kind":"photo","photo_id":"<uuid>"}`. The id is client-minted, names
--     the object in the `photo` bucket, and the bytes are uploaded after the List saves -- row
--     first, bytes second, for the reason 20261002160000_photo.sql's header gives.
--   * The bucket's policies reach an icon's object for whoever can see its List, exactly as they
--     reach a Photo's for whoever can see its Entry's List. Owner-only today, like the rest.
--   * Replacing or removing a photo icon, or deleting its List, deletes the old object through the
--     Storage API from a trigger (ADR-0006), using the same request the Photo purge sends.
--   * An icon and an Entry Photo share the bucket, so one id may name only one of them. Otherwise
--     a List could claim another Account's object: reading it through the icon, and deleting it by
--     changing icon.
--   * `public_photo_ids` answers for a Public List's icon too, so `sign-photo-urls` signs it for
--     the Share Link page and Profiles.
--
-- Existing inline icons can't be uploaded from SQL -- Storage takes bytes only through its API, and
-- pg_net sends only JSON bodies. So this migration moves each one's bytes into
-- `list_icon_pending_upload` and repoints the List at a fresh id, and
-- `supabase/scripts/upload-migrated-list-icons/main.ts` uploads them afterwards. Until it runs, such
-- an icon renders as the placeholder, as any Photo whose bytes haven't arrived does.

-- The photo id a `list.icon` names, if it is a photo icon naming a well-formed one.
create or replace function list_icon_photo_id(icon jsonb)
returns uuid
language sql
immutable
as $$
    select case when icon ->> 'kind' = 'photo' then public.photo_id_for_object(icon ->> 'photo_id') end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Inline icons, moved aside

-- Written by this migration only, read and emptied by the upload script as service_role. No client
-- has any business with it: no policies, and no grants beyond service_role's.
create table list_icon_pending_upload (
    photo_id uuid primary key,
    list_id uuid not null references list (id) on delete cascade,
    jpeg_base64 text not null
);

alter table list_icon_pending_upload enable row level security;
revoke all on list_icon_pending_upload from public, anon, authenticated;

alter table list drop constraint list_icon_photo_size;

-- A photo icon whose bytes don't decode as anything (no `jpeg_base64` at all) had nothing to show
-- and has nothing to move, so it simply becomes no icon.
with moved as (
    select id as list_id, gen_random_uuid() as photo_id, icon ->> 'jpeg_base64' as jpeg_base64
    from list
    where icon ->> 'kind' = 'photo'
),
pending as (
    insert into list_icon_pending_upload (photo_id, list_id, jpeg_base64)
    select photo_id, list_id, jpeg_base64 from moved where jpeg_base64 is not null
)
update list
set icon = case
    when moved.jpeg_base64 is null then null
    else jsonb_build_object('kind', 'photo', 'photo_id', moved.photo_id)
end
from moved
where list.id = moved.list_id;

alter table list
    add constraint list_icon_photo_shape check (
        icon is null
        or icon ->> 'kind' <> 'photo'
        or (list_icon_photo_id(icon) is not null and not icon ? 'jpeg_base64')
    );

-- One List per icon object. The guard below says so with a clearer error, and covers Photos too;
-- this is the backstop against two concurrent claims it can't see.
create unique index list_icon_photo_id_key on list (list_icon_photo_id(icon))
    where list_icon_photo_id(icon) is not null;

-- ---------------------------------------------------------------------------------------------
-- One object, one owner

-- Refuses a List icon naming an object an Entry Photo or another List's icon already names, and an
-- Entry Photo naming one a List icon names. Security definer: the claim to refuse is usually one
-- the caller can't see, which is the whole point. 'CT008'.
--
-- Either also refuses an id whose bytes are already in the bucket. An honest claim always comes
-- before its bytes (row first, bytes second), so bytes already there are ones a failed purge left
-- behind, and claiming them would hand someone else's photo to whoever guessed the id.
create or replace function check_list_icon_photo_unclaimed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    claimed_id uuid := list_icon_photo_id(new.icon);
begin
    if claimed_id is not null
       and (tg_op = 'INSERT' or claimed_id is distinct from list_icon_photo_id(old.icon))
       and (
           exists (select 1 from photo where id = claimed_id)
           or exists (select 1 from list where list_icon_photo_id(icon) = claimed_id and id <> new.id)
           or exists (select 1 from storage.objects where bucket_id = 'photo' and name = claimed_id::text)
       ) then
        raise exception 'photo % already belongs to something else', claimed_id using errcode = 'CT008';
    end if;
    return new;
end;
$$;

create trigger list_icon_photo_unclaimed
    before insert or update of icon on list
    for each row
    execute function check_list_icon_photo_unclaimed();

create or replace function check_photo_unclaimed_by_list_icon()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if exists (select 1 from list where list_icon_photo_id(icon) = new.id)
       or exists (select 1 from storage.objects where bucket_id = 'photo' and name = new.id::text) then
        raise exception 'photo % already belongs to something else', new.id using errcode = 'CT008';
    end if;
    return new;
end;
$$;

create trigger photo_unclaimed_by_list_icon
    before insert on photo
    for each row
    execute function check_photo_unclaimed_by_list_icon();

-- ---------------------------------------------------------------------------------------------
-- Storage policies, now reaching icons

-- As 20261002160000_photo.sql defines it, plus a List icon: visible to whoever can see its List.
-- `can_write_photo` and the three Storage policies all read through this, so they follow.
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
    )
    or exists (
        select 1
        from list l
        where list_icon_photo_id(l.icon) = photo_id_for_object(object_name)
          and l.account_id = auth.uid()
    );
$$;

-- As 20261002160000_photo.sql defines it, plus a Public List's icon.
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
      and l.visibility = 'public'
    union
    select list_icon_photo_id(l.icon)
    from list l
    where list_icon_photo_id(l.icon) = any(p_photo_ids)
      and l.visibility = 'public';
$$;

-- ---------------------------------------------------------------------------------------------
-- Purge (ADR-0006)

-- The Storage API delete `purge_photo_object` always sent, lifted out so the icon purge sends the
-- same one. See 20261002160000_photo.sql for the Vault secrets and why it fails loudly without
-- them. It deletes any object in the bucket, so nobody calls it but the triggers below.
create or replace function delete_photo_object(p_photo_id uuid)
returns void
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
        url := base_url || '/storage/v1/object/photo/' || p_photo_id::text,
        headers := jsonb_build_object('Authorization', 'Bearer ' || service_key, 'apikey', service_key)
    );
end;
$$;

revoke execute on function delete_photo_object(uuid) from public, anon, authenticated;

create or replace function purge_photo_object()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    perform delete_photo_object(old.id);
    return null;
end;
$$;

-- An icon replaced or removed takes its bytes with it -- and, if the migration's upload hasn't run
-- yet, its bytes waiting in `list_icon_pending_upload`, so they are never uploaded at all. (A
-- deleted List's pending row goes by cascade.)
create or replace function purge_list_icon_object()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
    old_photo_id uuid := list_icon_photo_id(old.icon);
begin
    delete from list_icon_pending_upload where photo_id = old_photo_id;
    perform delete_photo_object(old_photo_id);
    return null;
end;
$$;

create trigger list_icon_purge_on_change
    after update of icon on list
    for each row
    when (
        list_icon_photo_id(old.icon) is not null
        and list_icon_photo_id(old.icon) is distinct from list_icon_photo_id(new.icon)
    )
    execute function purge_list_icon_object();

create trigger list_icon_purge_on_delete
    after delete on list
    for each row
    when (list_icon_photo_id(old.icon) is not null)
    execute function purge_list_icon_object();
