-- #91, continued: a Profile its Account edits itself -- display name, a bio of at most 160
-- characters, and a profile picture (CONTEXT.md, Profile).
--
-- - The Account updates its own `profile` row directly, as `list` details are written: those three
--   columns only, so the Handle stays out of reach of any client.
-- - The picture is held exactly as a List photo icon is (20261007120000_list_icon_photo.sql): its
--   bytes in the `photo` bucket under a client-minted id, uploaded after the row names it, one id
--   naming only one thing, and purged the moment it's replaced or its Account goes (ADR-0006).
--   Unlike an icon, anyone signed in may see it, and `public_photo_ids` signs it for the web
--   Profile: a Profile is public.
-- - `load_profile` gains the bio and picture, and `load_watched_lists` names each live Watched
--   List's owner, so the app can link to their Profile.

alter table profile
    add column bio text check (
        bio is null or (bio = btrim(bio) and char_length(bio) between 1 and 160)
    ),
    add column picture_photo_id uuid unique;

-- What a client may do to `profile`: read its own row (profile_select_own) and change these three
-- columns of it. Creating it is `ensure_profile`'s; it goes only with its Account.
revoke insert, update, delete on profile from authenticated;
grant update (display_name, bio, picture_photo_id) on profile to authenticated;

create policy profile_update_own on profile
    for update
    using (account_id = auth.uid())
    with check (account_id = auth.uid());

-- ---------------------------------------------------------------------------------------------
-- One id, one owner of it

-- Whether anything other than `except_account`'s picture already names this photo id -- an Entry
-- Photo, a List icon, another Account's picture -- or bytes a failed purge left in the bucket. The
-- three claim guards below all ask it.
create or replace function photo_id_claimed(p_photo_id uuid, p_except_list uuid, p_except_account uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from photo where id = p_photo_id)
        or exists (
            select 1 from list
            where list_icon_photo_id(icon) = p_photo_id and id is distinct from p_except_list
        )
        or exists (
            select 1 from profile
            where picture_photo_id = p_photo_id and account_id is distinct from p_except_account
        )
        or exists (select 1 from storage.objects where bucket_id = 'photo' and name = p_photo_id::text);
$$;

revoke execute on function photo_id_claimed(uuid, uuid, uuid) from public, anon, authenticated;

create or replace function check_profile_picture_unclaimed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if new.picture_photo_id is not null
       and (tg_op = 'INSERT' or new.picture_photo_id is distinct from old.picture_photo_id)
       and photo_id_claimed(new.picture_photo_id, null, new.account_id) then
        raise exception 'photo % already belongs to something else', new.picture_photo_id using errcode = 'CT008';
    end if;
    return new;
end;
$$;

create trigger profile_picture_unclaimed
    before insert or update of picture_photo_id on profile
    for each row
    execute function check_profile_picture_unclaimed();

-- As 20261007120000_list_icon_photo.sql defines it, now refusing a profile picture's id too.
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
       and photo_id_claimed(claimed_id, new.id, null) then
        raise exception 'photo % already belongs to something else', claimed_id using errcode = 'CT008';
    end if;
    return new;
end;
$$;

-- What 20261007120000_list_icon_photo.sql's `check_photo_unclaimed_by_list_icon` did, now refusing a
-- profile picture's id too -- and so renamed for what it guards: an Entry Photo claiming an id
-- anything else already names.
create or replace function check_entry_photo_unclaimed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if exists (select 1 from list where list_icon_photo_id(icon) = new.id)
       or exists (select 1 from profile where picture_photo_id = new.id)
       or exists (select 1 from storage.objects where bucket_id = 'photo' and name = new.id::text) then
        raise exception 'photo % already belongs to something else', new.id using errcode = 'CT008';
    end if;
    return new;
end;
$$;

drop trigger photo_unclaimed_by_list_icon on photo;
drop function check_photo_unclaimed_by_list_icon();

create trigger photo_unclaimed
    before insert on photo
    for each row
    execute function check_entry_photo_unclaimed();

-- ---------------------------------------------------------------------------------------------
-- Who reaches the picture's bytes

-- As 20261008120000_sharing_grants_and_watch.sql defines it, plus a profile picture: anyone's to
-- see, a Profile being public.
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
        left join field f on f.id = p.field_id
        where p.id = photo_id_for_object(object_name)
          and p.deleted_at is null
          and e.deleted_at is null
          and (p.field_id is null or f.deleted_at is null)
          and can_view_list(e.list_id)
    )
    or exists (
        select 1
        from list l
        where list_icon_photo_id(l.icon) = photo_id_for_object(object_name)
          and can_view_list(l.id)
    )
    or exists (
        select 1 from profile where picture_photo_id = photo_id_for_object(object_name)
    );
$$;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, plus a profile picture: its own
-- Account's alone to write.
create or replace function can_write_photo(object_name text)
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
        left join field f on f.id = p.field_id
        where p.id = photo_id_for_object(object_name)
          and p.deleted_at is null
          and e.deleted_at is null
          and (p.field_id is null or f.deleted_at is null)
          and can_edit_list(e.list_id)
    )
    or exists (
        select 1
        from list l
        where list_icon_photo_id(l.icon) = photo_id_for_object(object_name)
          and owns_list(l.id)
    )
    or exists (
        select 1 from profile
        where picture_photo_id = photo_id_for_object(object_name) and account_id = auth.uid()
    );
$$;

-- As 20261007120000_list_icon_photo.sql defines it, plus every profile picture.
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
      and l.visibility = 'public'
    union
    select picture_photo_id
    from profile
    where picture_photo_id = any(p_photo_ids);
$$;

-- ---------------------------------------------------------------------------------------------
-- Purge (ADR-0006)

create or replace function purge_profile_picture_object()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    perform delete_photo_object(old.picture_photo_id);
    return null;
end;
$$;

revoke execute on function purge_profile_picture_object() from public, anon, authenticated;

create trigger profile_picture_purge_on_change
    after update of picture_photo_id on profile
    for each row
    when (old.picture_photo_id is not null and old.picture_photo_id is distinct from new.picture_photo_id)
    execute function purge_profile_picture_object();

-- An Account deleted takes its profile row by cascade, and the picture's bytes with it.
create trigger profile_picture_purge_on_delete
    after delete on profile
    for each row
    when (old.picture_photo_id is not null)
    execute function purge_profile_picture_object();

-- As 20261007140000_photo_purge_retry.sql defines it, with a profile picture among what claims
-- bytes: without it, the sweep would take every picture for an orphan.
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

-- ---------------------------------------------------------------------------------------------
-- Handles, again

-- As 20261008180000_profile_and_handle.sql defines it, but a reserved word yields no candidates at
-- all rather than suffixed ones: `curatr2` or `support2` would pass for Curatr itself as well as
-- `curatr` would. Such a name falls back to a random Handle.
create or replace function handle_candidates(p_display_name text)
returns setof text
language sql
stable
set search_path = public, extensions
as $$
    with base as (
        select left(regexp_replace(lower(unaccent(coalesce(p_display_name, ''))), '[^a-z0-9_]', '', 'g'), 20) as slug
    )
    select case when n = 1 then slug else left(slug, 20 - length(n::text)) || n end
    from base, lateral generate_series(1, 99) as n
    where char_length(slug) >= 3
      and not is_reserved_handle(slug)
    order by n;
$$;

-- ---------------------------------------------------------------------------------------------
-- Reading

-- As 20261008180000_profile_and_handle.sql defines it, plus the bio and picture, and each List's
-- Visibility -- always Public here -- so its `details` read as a `list` row's do.
create or replace function load_profile(p_handle text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    target profile;
begin
    select * into target from profile where handle = lower(p_handle);

    if target.account_id is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    return jsonb_build_object(
        'handle', target.handle,
        'display_name', target.display_name,
        'bio', target.bio,
        'picture_photo_id', target.picture_photo_id,
        'lists', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'list_id', l.id,
                    'share_token', s.token,
                    'details', jsonb_build_object(
                        'name', l.name,
                        'description', l.description,
                        'icon', l.icon,
                        'visibility', l.visibility
                    ),
                    'owner', case when l.account_id = target.account_id then null
                        else profile_summary(l.account_id) end
                )
                order by l.created_at desc, l.id
            )
            from list l
            join share_link s on s.list_id = l.id
            where l.visibility = 'public'
              and (
                  l.account_id = target.account_id
                  or exists (
                      select 1 from list_grant g
                      where g.list_id = l.id and g.account_id = target.account_id and g.permission = 'edit'
                  )
              )
        ), '[]'::jsonb)
    );
end;
$$;

-- `load_watched_lists` runs as its caller, so it needs this. Nothing it gives away is private: a
-- Handle and display name are what every Profile shows anyone.
grant execute on function profile_summary(uuid) to authenticated;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, plus each live Watched List's `owner`.
-- A dead tile names none: it carries only the name it last had, so nothing about it says why.
create or replace function load_watched_lists()
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(
        jsonb_agg(
            jsonb_build_object(
                'list_id', w.list_id,
                'list_name', coalesce(l.name, w.list_name),
                'details', case when l.id is not null then jsonb_build_object(
                    'name', l.name,
                    'description', l.description,
                    'icon', l.icon,
                    'visibility', l.visibility
                ) end,
                'permission', case
                    when l.id is null then null
                    when can_edit_list(l.id) then 'edit'
                    else 'view'
                end,
                'owner', case when l.id is not null then profile_summary(l.account_id) end
            )
            order by w.created_at desc, w.list_id
        ),
        '[]'::jsonb
    )
    from watch w
    left join list l on l.id = w.list_id
    where w.account_id = auth.uid();
$$;
