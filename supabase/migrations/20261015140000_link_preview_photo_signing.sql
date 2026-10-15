-- #107: a link's preview in the app shows the List's Photos, signed on the strength of the link.
--
-- Opening a grant-link or a Share Link in the app shows the List before anything is claimed or
-- Watched (`shared_list_preview`), and until now every Photo in it was a placeholder: Storage
-- signs a Photo only for an Account that can already see its List, which is exactly what the
-- person previewing can't yet do, and signed out there's no Account at all. `sign-photo-urls`
-- already signs a Share Link page's Photos by its token (#111); now it signs a grant-link's too.
--
-- - `grant_link_photo_ids` names the Photos a grant-link may have signed, for exactly as long as
--   `open_grant_link` would open it to the same caller. Both now decide through one function,
--   `grant_link_list_id`, so the two can't drift apart.
-- - Both links name the List's photo icon as well as its Entries' Photos, since the preview shows
--   it. A Public List's icon was already signed with no token at all, for the web Profile; a
--   Private List's is seen by no one else, so its grant-link is now the only way to it.

-- What a link's preview shows of a List's Photos: the live ones -- neither the Photo, its Entry
-- nor its Field deleted, as `can_view_photo` and `open_share_link` read them -- and its photo icon.
create or replace function list_preview_photo_ids(p_list_id uuid, p_photo_ids uuid[])
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
    select p.id
    from entry e
    join photo p on p.entry_id = e.id
    left join field f on f.id = p.field_id
    where e.list_id = p_list_id
      and p.id = any(p_photo_ids)
      and p.deleted_at is null
      and e.deleted_at is null
      and (p.field_id is null or f.deleted_at is null)
    union
    select list_icon_photo_id(l.icon)
    from list l
    where l.id = p_list_id
      and list_icon_photo_id(l.icon) = any(p_photo_ids);
$$;

revoke execute on function list_preview_photo_ids(uuid, uuid[]) from public, anon, authenticated;
grant execute on function list_preview_photo_ids(uuid, uuid[]) to service_role;

-- The List a grant-link opens to the caller right now, or null: one that exists, whose owner isn't
-- Quarantined, and that is either unclaimed and unexpired, or claimed by the caller while they can
-- still see the List. Read as `open_grant_link` read it before this, so it opens what it did.
create or replace function grant_link_list_id(p_token text)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
    select link.list_id
    from grant_link link
    where link.token = p_token
      and not list_owner_is_inert(link.list_id)
      and case
          when link.claimed_by = auth.uid() then can_view_list(link.list_id)
          else link.claimed_at is null and link.expires_at > now()
      end;
$$;

revoke execute on function grant_link_list_id(text) from public, anon, authenticated;

-- As 20261012160000_report_and_quarantine.sql defines it, deciding through `grant_link_list_id`.
create or replace function open_grant_link(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    target_list_id uuid := grant_link_list_id(p_token);
begin
    if target_list_id is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    return shared_list_preview(
        target_list_id,
        (select permission from grant_link where token = p_token)
    );
end;
$$;

-- Which of `p_photo_ids` a grant-link may have signed: those of its List's preview, while the link
-- opens it. Called with the caller's own Authorization, unlike `share_link_photo_ids`, because
-- whether a claimed link still opens depends on who is asking (`auth.uid()`) -- `sign-photo-urls`
-- forwards it. So anyone may call it: it names nothing `open_grant_link` doesn't already hand them.
create or replace function grant_link_photo_ids(p_token text, p_photo_ids uuid[])
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
    select list_preview_photo_ids(grant_link_list_id(p_token), p_photo_ids);
$$;

revoke execute on function grant_link_photo_ids(text, uuid[]) from public;
grant execute on function grant_link_photo_ids(text, uuid[]) to anon, authenticated;

-- As 20261014120000_share_link_photo_signing.sql defines it, through `list_preview_photo_ids`, so
-- naming the List's icon too.
create or replace function share_link_photo_ids(p_token text, p_photo_ids uuid[])
returns setof uuid
language sql
stable
set search_path = public
as $$
    select list_preview_photo_ids(l.id, p_photo_ids)
    from share_link s
    join list l on l.id = s.list_id
    where s.token = p_token
      and l.visibility = 'public';
$$;

revoke execute on function share_link_photo_ids(text, uuid[]) from public, anon, authenticated;
grant execute on function share_link_photo_ids(text, uuid[]) to service_role;
