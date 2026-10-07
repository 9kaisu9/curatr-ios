-- #102: a Photo purge that fails is retried until Storage confirms its object is gone.
--
-- `delete_photo_object` (20261007120000_list_icon_photo.sql) sends one Storage API delete through
-- pg_net, which is fire-and-forget: a non-2xx answer, a timeout, or no connection at all went
-- unnoticed, and the bytes outlived their row -- the orphan ADR-0006 exists to rule out.
--
--   * Every purge now records itself in `photo_purge`, with the id of the pg_net request it sent.
--   * `sweep_photo_purges`, run by pg_cron every five minutes, reads pg_net's answer for each purge
--     not yet done. A 2xx or a 404 is done: the bytes are gone, or there never were any. Anything
--     else is sent again. So is a request with no answer long after it was sent: pg_net keeps its
--     answers only for hours, and one can be lost.
--   * The sweep also purges any object in the bucket that no live Photo or List icon claims, purge
--     recorded or not. That covers the purges that failed before this migration, and bytes that
--     somehow arrive after their purge was confirmed.

create extension if not exists pg_cron with schema pg_catalog;

-- One row per object a purge has been asked to delete. Written only by `delete_photo_object` and
-- the sweep, both security definer. No client has any business with it: no policies, and no
-- grants beyond service_role's.
--
-- `request_id` and `sent_at` are the latest attempt's, null until the first is sent. `done_at` is
-- set once Storage confirms the object gone.
create table photo_purge (
    photo_id uuid primary key,
    requested_at timestamptz not null default now(),
    request_id bigint,
    sent_at timestamptz,
    attempts integer not null default 0,
    done_at timestamptz
);

create index photo_purge_pending_idx on photo_purge (photo_id) where done_at is null;

alter table photo_purge enable row level security;
revoke all on photo_purge from public, anon, authenticated;

-- The Storage API delete itself, returning pg_net's request id. Lifted out of
-- `delete_photo_object` so the sweep sends exactly the same request. See 20261002160000_photo.sql
-- for the Vault secrets and why it fails loudly without them.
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
        url := base_url || '/storage/v1/object/photo/' || p_photo_id::text,
        headers := jsonb_build_object('Authorization', 'Bearer ' || service_key, 'apikey', service_key)
    );
end;
$$;

revoke execute on function send_photo_object_delete(uuid) from public, anon, authenticated;

-- Sends the delete and records it, so the sweep can see whether it worked. A purge asked for again
-- (an id purged before) starts over as not done.
create or replace function delete_photo_object(p_photo_id uuid)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    insert into photo_purge (photo_id, request_id, sent_at, attempts)
    values (p_photo_id, send_photo_object_delete(p_photo_id), now(), 1)
    on conflict (photo_id) do update set
        request_id = excluded.request_id,
        sent_at = excluded.sent_at,
        attempts = photo_purge.attempts + 1,
        done_at = null;
end;
$$;

revoke execute on function delete_photo_object(uuid) from public, anon, authenticated;

-- Whether pg_net's answer to a Storage delete means the object is gone. Storage answers a missing
-- object with a 400 whose body carries `"statusCode":"404"`, not with a 404 status. That counts:
-- nothing was ever uploaded, or an earlier attempt already deleted it.
create or replace function photo_object_delete_succeeded(p_status_code integer, p_content text)
returns boolean
language sql
immutable
as $$
    select case
        when p_status_code between 200 and 299 or p_status_code = 404 then true
        when p_status_code = 400 and pg_input_is_valid(p_content, 'jsonb')
            then coalesce(p_content::jsonb ->> 'statusCode' = '404', false)
        else false
    end;
$$;

create or replace function sweep_photo_purges()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
    purge record;
begin
    -- Bytes nothing live claims, purge recorded or not. One confirmed done whose object is
    -- somehow still there starts over.
    insert into photo_purge (photo_id)
    select photo_id from (
        select photo_id_for_object(name) as photo_id from storage.objects where bucket_id = 'photo'
        except
        select id from photo where deleted_at is null
        except
        select list_icon_photo_id(icon) from list
    ) orphan
    where photo_id is not null
    on conflict (photo_id) do update set request_id = null, sent_at = null, done_at = null
        where photo_purge.done_at is not null;

    for purge in
        select p.photo_id, p.request_id, p.sent_at, r.id is not null as answered,
               photo_object_delete_succeeded(r.status_code, r.content) as succeeded
        from photo_purge p
        left join net._http_response r on r.id = p.request_id
        where p.done_at is null
        for update of p skip locked
    loop
        if purge.succeeded then
            update photo_purge set done_at = now() where photo_id = purge.photo_id;
        -- Unanswered for 10 minutes: pg_net times a request out after seconds, so its answer was
        -- lost or has expired.
        elsif purge.request_id is null
            or purge.answered
            or purge.sent_at < now() - interval '10 minutes'
        then
            perform delete_photo_object(purge.photo_id);
        end if;
    end loop;
end;
$$;

revoke execute on function sweep_photo_purges() from public, anon, authenticated;

select cron.schedule('sweep-photo-purges', '*/5 * * * *', 'select public.sweep_photo_purges()');
