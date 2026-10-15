-- A Photo's thumbnail: a small copy of its bytes the app stores beside them, as
-- `<photo id>.thumb`, so a tile -- every place a Photo shows today -- fetches tens of KB rather than
-- the full Photo. Without it the first view of each Photo waited on its full download.
--
-- The thumbnail belongs to its Photo in every respect, and gets there through one function:
-- `photo_id_for_object` now reads the Photo's id out of a thumbnail's name as well as out of the
-- Photo's own. Every Storage policy decides through `can_view_photo`/`can_write_photo`, and both
-- go through it, so whoever may write or see a Photo may write or see its thumbnail, and nobody
-- else. The orphan sweep reads names through it too, so a thumbnail outliving its Photo is found
-- like any other leftover bytes.
--
-- What has to change by hand is the purge (ADR-0006): its Storage delete named one object. It now
-- uses the bucket's bulk delete, naming both. A Photo whose thumbnail never arrived -- one stored
-- before thumbnails, or whose thumbnail upload failed -- is no different: Storage deletes what of
-- the two exists and answers 200 either way.
--
-- The `name = <photo id>` checks elsewhere (a List icon's or profile picture's "has it been
-- uploaded") are deliberately left as they are: they ask whether the Photo itself arrived.

-- The bulk delete carries its names in a body, which `net.http_delete` takes only from pg_net
-- 0.12 on. Refuse to apply rather than leave a purge that fails at its first Photo.
do $$
begin
    if not exists (
        select 1
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'net'
          and p.proname = 'http_delete'
          and 'body' = any(p.proargnames)
    ) then
        raise exception 'Photo thumbnails need pg_net''s net.http_delete with a body (pg_net 0.12 or later)';
    end if;
end;
$$;

-- A Photo id written as text, if that is all the text is. What `photo_id_for_object` was before
-- thumbnails, kept for where a Photo is named rather than an object: a List icon's `photo_id`.
create or replace function photo_id_from_text(value text)
returns uuid
language sql
immutable
as $$
    select case
        when value ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            then value::uuid
    end;
$$;

-- The Photo an object in the `photo` bucket belongs to: its own bytes, named by its id, or its
-- thumbnail, named `<id>.thumb`. Any other name belongs to no Photo.
create or replace function photo_id_for_object(object_name text)
returns uuid
language sql
immutable
as $$
    select photo_id_from_text(
        case when object_name ~ '\.thumb$' then left(object_name, -length('.thumb')) else object_name end
    );
$$;

-- As 20261007120000_list_icon_photo.sql defines it, but naming a Photo, never an object: an icon
-- names the Photo itself, so a thumbnail's name there is as malformed as any other.
create or replace function list_icon_photo_id(icon jsonb)
returns uuid
language sql
immutable
as $$
    select case when icon ->> 'kind' = 'photo' then public.photo_id_from_text(icon ->> 'photo_id') end;
$$;

-- As 20261007140000_photo_purge_retry.sql defines it, deleting the Photo's thumbnail along with its
-- bytes, in the bucket's one bulk delete.
create or replace function send_photo_object_delete(p_photo_id uuid)
returns bigint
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

    return net.http_delete(
        url := base_url || '/storage/v1/object/photo',
        headers := jsonb_build_object(
            'Authorization', 'Bearer ' || service_key,
            'apikey', service_key,
            'Content-Type', 'application/json'
        ),
        body := jsonb_build_object('prefixes', jsonb_build_array(p_photo_id::text, p_photo_id::text || '.thumb'))
    );
end;
$$;

revoke execute on function send_photo_object_delete(uuid) from public, anon, authenticated;
