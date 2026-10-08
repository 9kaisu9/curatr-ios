-- #91: every Account's Handle, and the Profile it addresses (CONTEXT.md's Handle and Profile).
--
-- - `profile` -- one row per Account: its Handle, immutable once assigned, and its display name.
-- - `handle_candidates` -- the Handles a display name slugifies to, in the order they're tried. A
--   pure function of the name, so the slugify, reserved-word and suffix rules test without I/O.
-- - `ensure_profile` -- assigns the Handle. Called by the app right after every sign-in, with the
--   name Apple gave: Apple hands it over once, on the Account's very first authorization, and only
--   to the app -- never in the identity token Supabase sees -- so no trigger on `auth.users` could
--   name the Handle after it. The first sign-in to complete is "Account creation" here; later ones
--   change nothing. Accounts that predate this get theirs below, from what sign-in recorded.
-- - `load_profile` -- what `/@handle` shows, to anyone, signed in or not.
--
-- Shared Lists now also name their owner (`shared_list_preview`'s `owner`), so a Share Link's page
-- can link to the owner's Profile.

create extension if not exists unaccent with schema extensions;

create table profile (
    account_id uuid primary key references auth.users (id) on delete cascade,
    handle text not null unique check (handle ~ '^[a-z0-9_]{3,20}$'),
    -- Null when sign-in gave no name: the Profile goes by its Handle then, never the email.
    display_name text check (
        display_name is null
        or (display_name = btrim(display_name) and char_length(display_name) between 1 and 50)
    ),
    created_at timestamptz not null default now()
);

-- Readable directly by its owner only; everyone else, signed out included, sees a Profile only as
-- `load_profile` shapes it. No client write policy: `ensure_profile` creates the row.
alter table profile enable row level security;
revoke all on profile from anon;

create policy profile_select_own on profile
    for select
    using (account_id = auth.uid());

-- No rename, no release-and-reclaim (CONTEXT.md, Handle): whoever is asking, a Handle stays put.
create or replace function keep_handle_immutable()
returns trigger
language plpgsql
as $$
begin
    if new.handle is distinct from old.handle then
        raise exception 'a Handle can''t be changed' using errcode = 'CT011';
    end if;
    return new;
end;
$$;

create trigger profile_handle_immutable
    before update on profile
    for each row
    execute function keep_handle_immutable();

-- ---------------------------------------------------------------------------------------------
-- Handles

-- Words no Handle may be, so none can shadow a path on the Share Link domain or pass for Curatr
-- itself: the Worker's route segments and ones it may grow, operational addresses, the brand.
create or replace function is_reserved_handle(p_handle text)
returns boolean
language sql
immutable
as $$
    select p_handle = any (array[
        -- route segments
        'share', 'watch', 'grant', 'invite', 'list', 'lists', 'entry', 'entries', 'profile',
        'app', 'api', 'www', 'static', 'assets', 'legal', 'privacy', 'terms', 'about', 'help',
        'settings', 'account', 'login', 'logout', 'signin', 'signup', 'report', 'download',
        -- operational addresses
        'support', 'admin', 'abuse', 'security', 'postmaster', 'webmaster', 'hostmaster',
        'noreply', 'no_reply', 'mail', 'root', 'operator', 'moderator', 'dmca', 'copyright',
        -- the brand
        'curatr', 'curatr_app', 'curatrapp', 'official', 'team', 'staff'
    ]);
$$;

-- The Handles a display name yields, in the order they're tried: the name lowercased, accents
-- folded, everything outside `[a-z0-9_]` stripped and the rest cut to 20 characters, then the same
-- with 2, 3, ... 99 appended, cut further to fit. Reserved words are left out. None at all when
-- fewer than three characters survive -- the caller falls back to a random Handle.
create or replace function handle_candidates(p_display_name text)
returns setof text
language sql
stable
set search_path = public, extensions
as $$
    with base as (
        select left(regexp_replace(lower(unaccent(coalesce(p_display_name, ''))), '[^a-z0-9_]', '', 'g'), 20) as slug
    )
    select candidate
    from base,
        lateral generate_series(1, 99) as n,
        lateral (
            select case when n = 1 then slug else left(slug, 20 - length(n::text)) || n end as candidate
        ) c
    where char_length(slug) >= 3
      and not is_reserved_handle(candidate)
    order by n;
$$;

-- `user_` and ten random letters and digits: what an Account gets when its name yields no free
-- candidate, or it gave none.
create or replace function random_handle()
returns text
language sql
volatile
as $$
    select 'user_' || string_agg(substr('abcdefghijklmnopqrstuvwxyz0123456789', (floor(random() * 36))::int + 1, 1), '')
    from generate_series(1, 10);
$$;

-- The name sign-in recorded for an Account, if any -- what a Profile starts from when the app
-- doesn't pass one.
create or replace function signed_in_display_name(p_account_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
        nullif(btrim(u.raw_user_meta_data ->> 'name'), '')
    )
    from auth.users u
    where u.id = p_account_id;
$$;

revoke execute on function signed_in_display_name(uuid) from public, anon, authenticated;

-- Creates the Account's profile row unless it already has one, with the first free candidate
-- Handle, else a random one. Racing another Account for the same Handle is settled by the unique
-- index: the loser moves on to the next candidate.
create or replace function create_profile(p_account_id uuid, p_display_name text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    name text := left(nullif(btrim(p_display_name), ''), 50);
    candidate text;
    inserted int;
begin
    name := nullif(btrim(name), '');

    for candidate in
        select c from handle_candidates(name) c
        union all
        select random_handle() from generate_series(1, 20)
    loop
        insert into profile (account_id, handle, display_name)
        values (p_account_id, candidate, name)
        on conflict do nothing;
        get diagnostics inserted = row_count;

        if inserted > 0 or exists (select 1 from profile where account_id = p_account_id) then
            return;
        end if;
    end loop;

    raise exception 'no free Handle for Account %', p_account_id;
end;
$$;

revoke execute on function create_profile(uuid, text) from public, anon, authenticated;

-- The app calls this after every sign-in, passing the name Apple gave, if it gave one. The first
-- call assigns the Handle; every later one just returns it. Returns `{handle, display_name}`.
create or replace function ensure_profile(p_display_name text default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
    if auth.uid() is null then
        raise exception 'sign in first' using errcode = '42501';
    end if;

    if not exists (select 1 from profile where account_id = auth.uid()) then
        perform create_profile(
            auth.uid(),
            coalesce(nullif(btrim(p_display_name), ''), signed_in_display_name(auth.uid()))
        );
    end if;

    return (
        select jsonb_build_object('handle', p.handle, 'display_name', p.display_name)
        from profile p
        where p.account_id = auth.uid()
    );
end;
$$;

revoke execute on function ensure_profile(text) from public, anon;
grant execute on function ensure_profile(text) to authenticated;

-- Every Account that signed in before Handles existed.
select create_profile(u.id, signed_in_display_name(u.id))
from auth.users u
where not exists (select 1 from profile p where p.account_id = u.id);

-- ---------------------------------------------------------------------------------------------
-- Reading a Profile

-- How a Profile is named wherever it's mentioned: `{handle, display_name}`, or null for an Account
-- with no profile yet.
create or replace function profile_summary(p_account_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select jsonb_build_object('handle', p.handle, 'display_name', p.display_name)
    from profile p
    where p.account_id = p_account_id;
$$;

revoke execute on function profile_summary(uuid) from public, anon, authenticated;

-- What `/@handle` shows, to anyone: the Handle, the display name, and every List the Account owns
-- or holds an edit grant on that is currently Public, newest first. Each List carries what its
-- card shows, the Share Link its card opens, and -- for one it doesn't own -- its owner. A Handle
-- nobody holds is 'CT010', the dead Share Link's answer, so a Worker serves both the one 404.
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
        'lists', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'list_id', l.id,
                    'share_token', s.token,
                    'details', jsonb_build_object(
                        'name', l.name,
                        'description', l.description,
                        'icon', l.icon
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

revoke execute on function load_profile(text) from public;
grant execute on function load_profile(text) to anon, authenticated;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, plus the List's `owner`.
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
        'owner', profile_summary(l.account_id),
        'schema', load_schema(l.id),
        'entries', load_entries(l.id)
    )
    from list l
    where l.id = p_list_id;
$$;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, now that Profiles exist: the display
-- name, else the Handle. Never the email, which an invitee never chose to show anyone.
create or replace function account_display_name(p_account_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        (select coalesce(p.display_name, '@' || p.handle) from profile p where p.account_id = p_account_id),
        signed_in_display_name(p_account_id),
        'Curatr user'
    );
$$;
