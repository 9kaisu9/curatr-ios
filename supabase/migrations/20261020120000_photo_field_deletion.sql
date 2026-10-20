-- #103: deleting a Photo Field deletes its Photos, bytes and all, as removing each Photo does.
--
-- Deleting a Field only ever set `field.deleted_at`. Its Photos' rows stayed live, so neither the
-- purge trigger on `photo` nor the orphan sweep ever touched their bytes, while every read path
-- already hid them: bytes kept forever that nothing could reach, outside the Entry cap ADR-0006's
-- bound rests on. A deleted Field never comes back (CONTEXT.md, Field), so there is nothing for
-- the bytes to be kept for.
--
--   * A Photo Field becoming deleted soft-deletes every live Photo in it, in the same transaction,
--     so `photo_purge_on_soft_delete` purges each one. A trigger rather than a step in
--     `apply_schema_fields`, so it binds whatever path a Field is deleted by.
--   * Photos already sitting in deleted Fields are deleted once, here, and purged the same way.
--   * The sweep no longer counts a Photo in a deleted Field or Entry as claiming its bytes, so the
--     bound holds even if some later path deletes one without its Photos.
--
-- Other Field Types' values are untouched: their rows stay for backend recovery (ADR-0002).

-- Security definer: RLS skips the rows it filters out rather than failing, so a caller whose own
-- policies can't update every one of the Field's Photos would otherwise delete the Field and leave
-- some of its Photos live without a word. Only the owner can delete a Field today, and the owner
-- can update every Photo in the List, but that shouldn't be what keeps the bytes bounded.
create or replace function delete_photo_field_photos()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    update photo
    set deleted_at = new.deleted_at
    where field_id = new.id and deleted_at is null;
    return null;
end;
$$;

create trigger field_delete_photos_on_soft_delete
    after update of deleted_at on field
    for each row
    when (new.type = 'photo' and old.deleted_at is null and new.deleted_at is not null)
    execute function delete_photo_field_photos();

revoke execute on function delete_photo_field_photos() from public, anon, authenticated;

-- Those already deleted. Each Photo takes its Field's moment, as one deleted from now on does.
update photo
set deleted_at = field.deleted_at
from field
where photo.field_id = field.id
  and field.deleted_at is not null
  and photo.deleted_at is null;

-- As 20261008200000_profile_picture_and_bio.sql defines it, with a live Photo meaning one whose
-- Entry and Field (if any) are live too -- what `can_view_photo` and `entry_json` already mean.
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
        select p.id
        from photo p
        join entry e on e.id = p.entry_id
        left join field f on f.id = p.field_id
        where p.deleted_at is null and e.deleted_at is null and f.deleted_at is null
        except
        select list_icon_photo_id(icon) from list
        except
        select picture_photo_id from profile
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
