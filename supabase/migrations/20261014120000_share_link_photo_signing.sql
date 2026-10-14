-- #111: the Share Link page's Photos signed on the strength of the current link, not just of the
-- List being Public.
--
-- Until now `sign-photo-urls` signed any live Photo of a Public List, given only its id. So
-- regenerating a Share Link killed the old link's page but not its Photos: anyone who kept the ids
-- from the old page's `<img>` URLs could go on minting fresh URLs for as long as the List stayed
-- Public. Now:
--
-- - `share_link_photo_ids` signs an Entry's Photo only for the token that opens its List right
--   now -- the one `share_link` holds, which a regenerate replaces and going Private removes.
-- - `public_photo_ids`, the token-less path, keeps only what the web Profile shows: Public Lists'
--   icons and profile pictures. No Entry's Photo is signed without a token any more.

-- A live Photo here is what `open_share_link` shows: neither it, its Entry nor its Field deleted.
create or replace function share_link_photo_ids(p_token text, p_photo_ids uuid[])
returns setof uuid
language sql
stable
set search_path = public
as $$
    select p.id
    from share_link s
    join list l on l.id = s.list_id
    join entry e on e.list_id = l.id
    join photo p on p.entry_id = e.id
    left join field f on f.id = p.field_id
    where s.token = p_token
      and p.id = any(p_photo_ids)
      and p.deleted_at is null
      and e.deleted_at is null
      and (p.field_id is null or f.deleted_at is null)
      and l.visibility = 'public';
$$;

revoke execute on function share_link_photo_ids(text, uuid[]) from public, anon, authenticated;
grant execute on function share_link_photo_ids(text, uuid[]) to service_role;

-- As 20261008200000_profile_picture_and_bio.sql defines it, without Entries' Photos: those are
-- `share_link_photo_ids`' now.
create or replace function public_photo_ids(p_photo_ids uuid[])
returns setof uuid
language sql
stable
set search_path = public
as $$
    select list_icon_photo_id(l.icon)
    from list l
    where list_icon_photo_id(l.icon) = any(p_photo_ids)
      and l.visibility = 'public'
    union
    select picture_photo_id
    from profile
    where picture_photo_id = any(p_photo_ids);
$$;
