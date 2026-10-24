-- #197, as #193 decided: a Profile is public only while its Account owns a Public List, its Handle
-- starts random and is the Account's to pick, and its display name starts empty (CONTEXT.md,
-- Handle and Profile). Partly reopens #30: Handles no longer come from the sign-in name, and can
-- change.
--
-- - `load_profile` answers 'CT010', every dead link's answer, unless the Account owns a Public List.
--   A Quarantine flips every Public List Private, so a Quarantined Account's Profile reads the same
--   way. An edit grant on someone else's Public List never opens the gate.
-- - `create_profile` gives a random Handle and no display name. The name sign-in gave is kept in
--   `signed_in_name`, readable by the Account alone, so its editor can offer it as a one-tap fill.
--   `account_display_name` stops falling back to it: an Account goes by its Handle until it writes a
--   name.
-- - `set_handle` picks or changes the Handle: free while the Profile isn't public, once every 30
--   days while it is. `/@old` dies at once, with no redirect, and the old Handle is held for this
--   Account for 30 days before anyone else may take it. Refused while the Account is inert or its
--   Profile is held. An operator's replacement still retires a Handle for good.
-- - `load_own_profile` is the Account's own Profile to edit, with whether it's public and when it
--   may next rename. `suggested_handle` and `mark_handle_prompted` serve the prompt the app shows the
--   first time a List goes Public.
--
-- New codes: 'CT019' not a Handle anyone may have (its shape, or a reserved word); 'CT020' that
-- Handle is taken; 'CT021' renamed too recently.

alter table profile
    add column signed_in_name text check (
        signed_in_name is null
        or (signed_in_name = btrim(signed_in_name) and char_length(signed_in_name) between 1 and 50)
    ),
    -- The last rename made while the Profile was public: what the 30-day limit counts from.
    add column public_rename_at timestamptz,
    -- When the first-Public Handle prompt was shown, or the Handle was picked some other way. Null
    -- until then.
    add column handle_prompted_at timestamptz;

-- A Handle an Account let go of, held for it alone for 30 days so nobody else can take it and pass
-- for the Account to whoever still has the old link.
create table released_handle (
    handle text primary key,
    account_id uuid not null references auth.users (id) on delete cascade,
    released_at timestamptz not null default now()
);

alter table released_handle enable row level security;
revoke all on released_handle from anon, authenticated;

create or replace function handle_hold_period()
returns interval
language sql
immutable
as $$
    select interval '30 days';
$$;

create or replace function handle_rename_interval()
returns interval
language sql
immutable
as $$
    select interval '30 days';
$$;

-- ---------------------------------------------------------------------------------------------
-- The gate

create or replace function profile_is_public(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from list where account_id = p_account_id and visibility = 'public');
$$;

revoke execute on function profile_is_public(uuid) from public, anon, authenticated;

-- As 20261012220000_account_deletion.sql defines it, behind the gate: a Profile whose Account owns
-- no Public List is 'CT010', exactly as a Handle nobody holds.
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

    if target.account_id is null or not profile_is_public(target.account_id) then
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
              and not account_is_quarantined(target.account_id)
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

-- As 20261008180000_profile_and_handle.sql defines it, never falling back to the name sign-in gave:
-- the display name if the Account wrote one, else its Handle.
create or replace function account_display_name(p_account_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        (select coalesce(p.display_name, '@' || p.handle) from profile p where p.account_id = p_account_id),
        'Curatr user'
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- Handles

-- Whether `p_handle` is someone else's: another Account's now, retired by an operator, or held for
-- the Account that let it go. Its own held Handle is free to the Account that released it.
create or replace function handle_unavailable_to(p_handle text, p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from profile where handle = p_handle and account_id <> p_account_id)
        or is_retired_handle(p_handle)
        or exists (
            select 1 from released_handle
            where handle = p_handle
              and account_id <> p_account_id
              and released_at > now() - handle_hold_period()
        );
$$;

revoke execute on function handle_unavailable_to(text, uuid) from public, anon, authenticated;

-- As 20261012200000_profile_hold.sql defines it, with a random Handle and no display name. The name
-- is kept as `signed_in_name`, for the Account's own editor and nobody else.
create or replace function create_profile(p_account_id uuid, p_display_name text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    name text := nullif(btrim(left(nullif(btrim(p_display_name), ''), 50)), '');
    candidate text;
    inserted int;
begin
    for candidate in
        select c from (select random_handle() from generate_series(1, 20)) candidates (c)
        where not handle_unavailable_to(c, p_account_id)
    loop
        insert into profile (account_id, handle, signed_in_name)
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

-- The signed-in Account's own Profile, to edit: `{handle, display_name, bio, picture_photo_id,
-- signed_in_name, is_public, renamable_from, handle_prompted}`. `renamable_from` is null when it may
-- rename now. Creates the Profile if a first sign-in couldn't.
create or replace function load_own_profile()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    caller uuid := auth.uid();
    own profile;
    public boolean;
begin
    if caller is null then
        raise exception 'sign in first' using errcode = '42501';
    end if;

    if not exists (select 1 from profile where account_id = caller) then
        perform create_profile(caller, signed_in_display_name(caller));
    end if;

    select * into own from profile where account_id = caller;
    public := profile_is_public(caller);

    return jsonb_build_object(
        'handle', own.handle,
        'display_name', own.display_name,
        'bio', own.bio,
        'picture_photo_id', own.picture_photo_id,
        'signed_in_name', own.signed_in_name,
        'is_public', public,
        'renamable_from', case
            when public and own.public_rename_at > now() - handle_rename_interval()
                then own.public_rename_at + handle_rename_interval()
        end,
        'handle_prompted', own.handle_prompted_at is not null
    );
end;
$$;

revoke execute on function load_own_profile() from public, anon;
grant execute on function load_own_profile() to authenticated;

-- Picks or changes the signed-in Account's Handle, in any case, and answers `load_own_profile`.
create or replace function set_handle(p_handle text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    caller uuid := auth.uid();
    wanted text := lower(btrim(coalesce(p_handle, '')));
    own profile;
    public boolean;
begin
    if caller is null then
        raise exception 'sign in first' using errcode = '42501';
    end if;

    perform raise_if_inert(caller);
    if profile_is_held(caller) then
        raise exception 'this Profile is held' using errcode = 'CT015';
    end if;

    if wanted !~ '^[a-z0-9_]{3,20}$' or is_reserved_handle(wanted) then
        raise exception 'not a Handle anyone may have' using errcode = 'CT019';
    end if;

    select * into own from profile where account_id = caller for update;
    if own.account_id is null then
        raise exception 'no Profile yet' using errcode = 'CT010';
    end if;
    if own.handle = wanted then
        return load_own_profile();
    end if;

    if handle_unavailable_to(wanted, caller) then
        raise exception 'that Handle is taken' using errcode = 'CT020';
    end if;

    public := profile_is_public(caller);
    if public and own.public_rename_at > now() - handle_rename_interval() then
        raise exception 'renamed too recently; next from %', own.public_rename_at + handle_rename_interval()
            using errcode = 'CT021';
    end if;

    delete from released_handle where released_at <= now() - handle_hold_period();
    delete from released_handle where handle = wanted and account_id = caller;
    insert into released_handle (handle, account_id) values (own.handle, caller)
    on conflict (handle) do update set account_id = excluded.account_id, released_at = now();

    begin
        perform set_config('curatr.replacing_handle', 'on', true);
        update profile
        set handle = wanted,
            public_rename_at = case when public then now() else public_rename_at end,
            handle_prompted_at = coalesce(handle_prompted_at, now())
        where account_id = caller;
        perform set_config('curatr.replacing_handle', 'off', true);
    exception when unique_violation then
        raise exception 'that Handle is taken' using errcode = 'CT020';
    end;

    return load_own_profile();
end;
$$;

revoke execute on function set_handle(text) from public, anon;
grant execute on function set_handle(text) to authenticated;

-- What the first-Public prompt pre-fills: the first free Handle the Account's own display name
-- yields, or null -- never one from the name sign-in gave.
create or replace function suggested_handle()
returns text
language sql
stable
security definer
set search_path = public
as $$
    select c
    from profile p, lateral handle_candidates(p.display_name) c
    where p.account_id = auth.uid()
      and c <> p.handle
      and not handle_unavailable_to(c, auth.uid())
    limit 1;
$$;

revoke execute on function suggested_handle() from public, anon;
grant execute on function suggested_handle() to authenticated;

-- The prompt was shown, picked from or skipped: it isn't shown again.
create or replace function mark_handle_prompted()
returns void
language sql
volatile
security definer
set search_path = public
as $$
    update profile set handle_prompted_at = coalesce(handle_prompted_at, now())
    where account_id = auth.uid() and handle_prompted_at is null;
$$;

revoke execute on function mark_handle_prompted() from public, anon;
grant execute on function mark_handle_prompted() to authenticated;

-- Every Profile so far was made before this: keep what sign-in recorded, privately.
update profile p set signed_in_name = nullif(btrim(left(signed_in_display_name(p.account_id), 50)), '')
where p.signed_in_name is null;

-- ---------------------------------------------------------------------------------------------
-- Reporting a Profile

-- As 20261012180000_report_a_profile.sql defines it, behind the same gate as `load_profile`:
-- otherwise a Report sent to a Handle would tell a prober the Account exists.
create or replace function submit_profile_report(
    p_handle text,
    p_category report_category,
    p_details text
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    subject uuid;
    report_id uuid;
begin
    select account_id into subject from profile where handle = lower(p_handle);

    if subject is null or not profile_is_public(subject) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    insert into report (category, details, subject_account_id, reporter_account_id)
    values (p_category, checked_report_details(p_details), subject, auth.uid())
    returning id into report_id;

    return report_id;
end;
$$;

-- As 20261021120000_web_report_limits.sql defines it, behind the same gate.
create or replace function submit_web_profile_report(
    p_handle text,
    p_category report_category,
    p_details text,
    p_reporter_ip inet
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    subject uuid;
    details text;
    report_id uuid;
begin
    select account_id into subject from profile where handle = lower(p_handle);

    if subject is null or not profile_is_public(subject) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    details := checked_report_details(p_details);

    if web_report_over_limit(p_reporter_ip, null, subject) then
        return null;
    end if;

    insert into report (category, details, subject_account_id, reporter_ip)
    values (p_category, details, subject, p_reporter_ip)
    returning id into report_id;

    return report_id;
end;
$$;
