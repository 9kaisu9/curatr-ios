-- #88: named grants, claimed through a grant-link, and Watch -- the rest of Sharing after #87's
-- Visibility and Share Link (CONTEXT.md's Sharing, Permission and Watch; ADR-0003, ADR-0004).
--
-- Three new tables:
--
-- - `list_grant` -- a named grant of a Permission (view or edit) on one List to one Account.
-- - `grant_link` -- the single-use, expiring bearer link an owner generates for one invitee. It
--   resolves into a `list_grant` row when claimed, and is never the grant itself.
-- - `watch` -- a List an Account reaches without owning it, so it shows among that Account's
--   Lists. Claiming a grant-link Watches its List; so does choosing Watch on a Public List's
--   Share Link, which needs no grant at all.
--
-- Access is decided in one place, `can_view_list`/`can_edit_list`, and every owner-only policy
-- that should now admit grant-holders and Watchers reads through them instead of `owns_list`. The
-- owner-only things stay on `owns_list`: the Schema (`field`/`field_option` writes, `save_schema`),
-- List identity and Visibility (`list` update), the Share Link, grant-links and the membership
-- list -- so onward-sharing stays the owner's alone.
--
-- 'CT010' is "no such link": a token matching nothing, a grant-link already claimed by someone
-- else, an expired one, and a Share Link since regenerated are all the same answer, so a probe
-- learns nothing from the difference.

create type permission as enum ('view', 'edit');

-- How long a grant-link lasts once generated. Data, not code, like the Entry cap beside it.
alter table app_config add column grant_link_lifetime interval not null default interval '7 days';

-- ---------------------------------------------------------------------------------------------
-- Tables

create table list_grant (
    list_id uuid not null references list (id) on delete cascade,
    account_id uuid not null references auth.users (id) on delete cascade,
    permission permission not null,
    created_at timestamptz not null default now(),
    primary key (list_id, account_id)
);

create index list_grant_account_id_idx on list_grant (account_id);

-- No client write policy: a grant comes into being only by claiming a grant-link, and leaves only
-- by the owner revoking it, both through the security-definer functions below. Readable by the
-- grant-holder (their own) and by the List's owner.
alter table list_grant enable row level security;
revoke all on list_grant from anon;

create policy list_grant_select on list_grant
    for select
    using (account_id = auth.uid() or owns_list(list_id));

-- The token is a bearer secret -- holding it is what lets someone claim -- so no client reads this
-- table at all, owner included. Everything goes through the functions below.
create table grant_link (
    token text primary key,
    list_id uuid not null references list (id) on delete cascade,
    permission permission not null,
    created_at timestamptz not null default now(),
    expires_at timestamptz not null,
    claimed_at timestamptz,
    claimed_by uuid references auth.users (id) on delete set null
);

alter table grant_link enable row level security;
revoke all on grant_link from anon, authenticated;

-- `list_id` deliberately has no foreign key. A Watch outlives its List's access, and its List,
-- as a dead tile the watcher dismisses themselves (CONTEXT.md, Watch) -- a cascade would turn a
-- deleted List into exactly the silent disappearance that rules out.
--
-- `list_name` is the name the dead tile shows, once the List itself can't be read. It follows
-- every rename while the List is still there (`sync_watch_list_name` below).
--
-- `share_link_token` is the Share Link a Public-List Watch was made through. Regenerating the
-- Share Link revokes it "for everyone watching at once" (CONTEXT.md, Share Link), so that Watch
-- reaches the List only while this still is its token. Null for a Watch made by claiming a grant,
-- whose access is the grant's.
create table watch (
    account_id uuid not null references auth.users (id) on delete cascade,
    list_id uuid not null,
    list_name text not null,
    share_link_token text,
    created_at timestamptz not null default now(),
    primary key (account_id, list_id)
);

create index watch_list_id_idx on watch (list_id);

-- A watcher reads and dismisses their own Watches; creating one goes through the functions below,
-- which check there's something to Watch. Dismissing a live one is allowed too -- it only takes
-- the List out of the watcher's own browser, and leaves any grant they hold as it was.
alter table watch enable row level security;
revoke all on watch from anon;

create policy watch_select_own on watch
    for select
    using (account_id = auth.uid());

create policy watch_delete_own on watch
    for delete
    using (account_id = auth.uid());

-- ---------------------------------------------------------------------------------------------
-- Access

-- Who can see a List: its owner, anyone holding a named grant of either Permission, and anyone
-- Watching it through its current Share Link (a `share_link` row exists only while the List is
-- Public, so setting it Private ends that too). Security definer for the same reason `owns_list`
-- is. Everything else that's visible to "whoever can see the List" -- Fields, Options, Entries,
-- values, Photos, the icon -- reads through this, so losing access loses all of it at once.
--
-- Quarantine (#93) and Account Deletion (#95) end access to an owner's Lists too; they belong here.
create or replace function can_view_list(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select owns_list(target_list_id)
        or exists (
            select 1 from list_grant g
            where g.list_id = target_list_id and g.account_id = auth.uid()
        )
        or exists (
            select 1
            from watch w
            join share_link s on s.list_id = w.list_id and s.token = w.share_link_token
            where w.list_id = target_list_id and w.account_id = auth.uid()
        );
$$;

-- Who can add and change Entries: the owner, and an edit grant-holder. Never a Share Link Watcher,
-- whose Permission is view only.
create or replace function can_edit_list(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select owns_list(target_list_id)
        or exists (
            select 1 from list_grant g
            where g.list_id = target_list_id and g.account_id = auth.uid() and g.permission = 'edit'
        );
$$;

create or replace function can_view_entry(target_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select can_view_list(e.list_id) from entry e where e.id = target_entry_id), false);
$$;

create or replace function can_edit_entry(target_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select can_edit_list(e.list_id) from entry e where e.id = target_entry_id), false);
$$;

create or replace function can_view_field(target_field_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select can_view_list(f.list_id) from field f where f.id = target_field_id), false);
$$;

-- ---------------------------------------------------------------------------------------------
-- Policies, widened from owner-only

-- `list` itself: readable by anyone who can see it, still written only by its owner -- which is
-- what keeps Name, description, icon and Visibility owner-only.
--
-- The owner is tested on the row itself, not through `can_view_list`: `create_list`'s
-- `insert ... on conflict` has this policy checked against the row being inserted, which no
-- lookup by id can see yet.
drop policy list_select_own on list;
create policy list_select on list
    for select
    using (account_id = auth.uid() or can_view_list(id));

-- The Schema: readable by anyone who can see the List; its write policies stay owner-only.
drop policy field_select_own on field;
create policy field_select on field
    for select
    using (can_view_list(list_id));

drop policy field_option_select_own on field_option;
create policy field_option_select on field_option
    for select
    using (can_view_field(field_id));

-- Entries, their values and their Photos: read by anyone who can see the List, written by the
-- owner and edit grant-holders. Every Entry RPC is security invoker, so they all follow.
drop policy entry_select_own on entry;
drop policy entry_insert_own on entry;
drop policy entry_update_own on entry;

create policy entry_select on entry
    for select
    using (can_view_list(list_id));

create policy entry_insert on entry
    for insert
    with check (can_edit_list(list_id));

create policy entry_update on entry
    for update
    using (can_edit_list(list_id))
    with check (can_edit_list(list_id));

drop policy field_value_select_own on field_value;
drop policy field_value_insert_own on field_value;
drop policy field_value_update_own on field_value;
drop policy field_value_delete_own on field_value;

create policy field_value_select on field_value
    for select
    using (can_view_entry(entry_id));

create policy field_value_insert on field_value
    for insert
    with check (can_edit_entry(entry_id));

create policy field_value_update on field_value
    for update
    using (can_edit_entry(entry_id))
    with check (can_edit_entry(entry_id));

create policy field_value_delete on field_value
    for delete
    using (can_edit_entry(entry_id));

drop policy photo_select_own on photo;
drop policy photo_insert_own on photo;
drop policy photo_update_own on photo;

create policy photo_select on photo
    for select
    using (can_view_entry(entry_id));

create policy photo_insert on photo
    for insert
    with check (can_edit_entry(entry_id));

create policy photo_update on photo
    for update
    using (can_edit_entry(entry_id))
    with check (can_edit_entry(entry_id));

-- As 20261007120000_list_icon_photo.sql defines it, with "can see the List" now meaning
-- `can_view_list` rather than owning it.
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
    );
$$;

-- The split 20261002160000_photo.sql anticipated: viewing a Photo no longer means being able to
-- write its bytes. An Entry's Photo is written by whoever can edit its List; a List icon only by
-- the owner, since it's part of List identity.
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
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- Watch upkeep

-- Keeps a Watch's dead-tile name current only while its watcher can still read the List -- through a
-- grant, or the current Share Link. A Watch that has already lost access keeps the name it last
-- saw: following renames afterwards would keep telling someone about a List they can no longer see.
-- Security definer: the owner renaming has no policy on other Accounts' Watches.
create or replace function sync_watch_list_name()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if old.name is distinct from new.name then
        update watch w set list_name = new.name
        where w.list_id = new.id
          and (
              exists (select 1 from list_grant g where g.list_id = w.list_id and g.account_id = w.account_id)
              or exists (select 1 from share_link s where s.list_id = w.list_id and s.token = w.share_link_token)
          );
    end if;
    return null;
end;
$$;

revoke execute on function sync_watch_list_name() from public, anon, authenticated;

create trigger list_sync_watch_list_name
    after update of name on list
    for each row
    execute function sync_watch_list_name();

-- ---------------------------------------------------------------------------------------------
-- Identity

-- What the owner sees for a grant-holder or Watcher (ADR-0004: identity, not merely a count).
-- Profiles and Handles (#91) don't exist yet, so this is the display name sign-in gave us, else
-- the email. Owner-facing only: it's read by `load_membership`, never shown to a third party.
create or replace function account_display_name(p_account_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
        nullif(trim(u.raw_user_meta_data ->> 'name'), ''),
        u.email,
        'Curatr user'
    )
    from auth.users u
    where u.id = p_account_id;
$$;

revoke execute on function account_display_name(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Grant-links

-- Generates a single-use, expiring grant-link of the given Permission and returns its token.
-- Owner-only -- onward-sharing is never a grant-holder's -- with 'CT002' worded and coded as
-- `save_schema`'s, so a probe can't tell someone else's List from a missing one. The token is
-- shaped like a Share Link's: 192 random bits, URL-safe.
create or replace function create_grant_link(p_list_id uuid, p_permission permission)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    new_token text := new_share_link_token();
begin
    if not owns_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    insert into grant_link (token, list_id, permission, expires_at)
    select new_token, p_list_id, p_permission, now() + grant_link_lifetime
    from app_config;

    return new_token;
end;
$$;

revoke execute on function create_grant_link(uuid, permission) from public, anon;
grant execute on function create_grant_link(uuid, permission) to authenticated;

-- What opening a link shows before anything is claimed or Watched: the List's identity, its
-- Schema, its Entries, and the Permission the link would give. Read as the definer, so it shows
-- the List whoever is asking -- the caller's right to see it is the link, which the callers below
-- check. Shaped so the client reads `details` like a `list` row, `schema` like `load_schema`'s
-- result and `entries` like `load_entries`'.
create or replace function shared_list_preview(p_list_id uuid, p_permission permission)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select jsonb_build_object(
        'list_id', l.id,
        'permission', p_permission,
        'details', jsonb_build_object(
            'name', l.name,
            'description', l.description,
            'icon', l.icon,
            'visibility', l.visibility
        ),
        'schema', load_schema(l.id),
        'entries', load_entries(l.id)
    )
    from list l
    where l.id = p_list_id;
$$;

revoke execute on function shared_list_preview(uuid, permission) from public, anon, authenticated;

-- Opening a grant-link: no sign-in needed, and nothing recorded -- the link is neither used up nor
-- turned into a grant (ADR-0004: a Private List's temporary link opens anonymously). A link this
-- caller already claimed still opens, so following it again isn't an error -- but only while they
-- can still see the List. Once their grant is revoked, the link they claimed opens nothing.
create or replace function open_grant_link(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    link grant_link;
begin
    select * into link from grant_link where token = p_token;

    if link.token is null
        or (link.claimed_by = auth.uid() and not can_view_list(link.list_id))
        or (link.claimed_by is distinct from auth.uid()
            and (link.claimed_at is not null or link.expires_at <= now())) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    return shared_list_preview(link.list_id, link.permission);
end;
$$;

revoke execute on function open_grant_link(text) from public;
grant execute on function open_grant_link(text) to anon, authenticated;

-- Claiming a grant-link: requires sign-in, uses the link up, grants its Permission to the caller,
-- and Watches the List so it appears among theirs. Returns the List's id.
--
-- Retry-safe: claiming a link this caller already claimed succeeds again, and puts back a Watch they
-- dismissed meanwhile. A view link never
-- downgrades an edit grant already held (`permission` orders view before edit). The owner
-- following their own link reaches their List without using it up, so it still works for the
-- invitee it was meant for.
create or replace function claim_grant_link(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
    link grant_link;
    caller uuid := auth.uid();
begin
    select * into link from grant_link where token = p_token for update;

    if link.token is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    if owns_list(link.list_id) then
        return link.list_id;
    end if;

    -- A retry, or following the link again after dismissing the List: the grant is already there,
    -- so only the Watch may need putting back.
    if link.claimed_by = caller then
        insert into watch (account_id, list_id, list_name)
        select caller, l.id, l.name from list l where l.id = link.list_id
        on conflict (account_id, list_id) do nothing;
        return link.list_id;
    end if;

    if link.claimed_at is not null or link.expires_at <= now() then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    insert into list_grant (list_id, account_id, permission)
    values (link.list_id, caller, link.permission)
    on conflict (list_id, account_id)
        do update set permission = greatest(list_grant.permission, excluded.permission);

    insert into watch (account_id, list_id, list_name)
    select caller, l.id, l.name from list l where l.id = link.list_id
    on conflict (account_id, list_id) do nothing;

    update grant_link set claimed_at = now(), claimed_by = caller where token = p_token;

    return link.list_id;
end;
$$;

revoke execute on function claim_grant_link(text) from public, anon;
grant execute on function claim_grant_link(text) to authenticated;

-- Removes one Account's grant, leaving everyone else's alone. Their Watch stays, so the List turns
-- into a dead tile for them rather than vanishing. Owner-only ('CT002'); revoking a grant that's
-- already gone succeeds, so a retried revoke doesn't report a failure.
create or replace function revoke_grant(p_list_id uuid, p_account_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if not owns_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    delete from list_grant where list_id = p_list_id and account_id = p_account_id;
end;
$$;

revoke execute on function revoke_grant(uuid, uuid) from public, anon;
grant execute on function revoke_grant(uuid, uuid) to authenticated;

-- The owner's membership list: every named grant, view apart from edit, and every Account Watching
-- through the current Share Link (ADR-0004). A Watcher who also holds a grant appears once, under
-- grants. Owner-only ('CT002').
create or replace function load_membership(p_list_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
    if not owns_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    return jsonb_build_object(
        'grants', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'account_id', g.account_id,
                    'name', account_display_name(g.account_id),
                    'permission', g.permission
                )
                order by g.created_at, g.account_id
            )
            from list_grant g
            where g.list_id = p_list_id
        ), '[]'::jsonb),
        'watchers', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'account_id', w.account_id,
                    'name', account_display_name(w.account_id)
                )
                order by w.created_at, w.account_id
            )
            from watch w
            join share_link s on s.list_id = w.list_id and s.token = w.share_link_token
            where w.list_id = p_list_id
              and not exists (
                  select 1 from list_grant g where g.list_id = w.list_id and g.account_id = w.account_id
              )
        ), '[]'::jsonb)
    );
end;
$$;

revoke execute on function load_membership(uuid) from public, anon;
grant execute on function load_membership(uuid) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Share Links, opened in the app

-- Opening a Public List's Share Link in the app, before choosing to Watch: the same preview a
-- grant-link gives, at view. Anonymous like the Share Link page (#89) itself.
create or replace function open_share_link(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    target_list_id uuid;
begin
    select list_id into target_list_id from share_link where token = p_token;

    if target_list_id is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    return shared_list_preview(target_list_id, 'view');
end;
$$;

revoke execute on function open_share_link(text) from public;
grant execute on function open_share_link(text) to anon, authenticated;

-- Watching a Public List from its Share Link: requires sign-in, needs no grant. Returns the List's
-- id. Watching again through a newer token -- after the old one was regenerated -- picks the newer
-- one up. The owner following their own Share Link just reaches their List.
create or replace function watch_share_link(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
    target_list_id uuid;
begin
    select list_id into target_list_id from share_link where token = p_token;

    if target_list_id is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    if owns_list(target_list_id) then
        return target_list_id;
    end if;

    insert into watch (account_id, list_id, list_name, share_link_token)
    select auth.uid(), l.id, l.name, p_token from list l where l.id = target_list_id
    on conflict (account_id, list_id)
        do update set share_link_token = excluded.share_link_token;

    return target_list_id;
end;
$$;

revoke execute on function watch_share_link(text) from public, anon;
grant execute on function watch_share_link(text) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Watched Lists

-- Every List the caller Watches, newest Watch first. One the caller can still see carries its
-- identity (`details`, shaped like a `list` row) and the caller's Permission on it; one they can't
-- carries only the name it last had, and is the dead tile. Whatever ended the access, the two
-- shapes are the only ones there are, so nothing here can tell a watcher why (ADR-0003).
--
-- Security invoker: `list` RLS is what decides which Watches still reach their List.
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
                end
            )
            order by w.created_at desc, w.list_id
        ),
        '[]'::jsonb
    )
    from watch w
    left join list l on l.id = w.list_id
    where w.account_id = auth.uid();
$$;
