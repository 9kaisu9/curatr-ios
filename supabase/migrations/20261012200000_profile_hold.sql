-- #94, continued: the operator's remedy for an upheld Report on a Profile's own content -- its
-- display name, Handle, picture or bio -- which neither rung of 20261012160000_report_and_quarantine.sql
-- touches. A Profile hold:
--
-- - clears the display name, bio and picture (the picture's bytes go at once, by
--   `profile_picture_purge_on_change`, per ADR-0006);
-- - optionally swaps the Handle for a fresh random one. The old Handle is retired: its `/@handle`
--   becomes a dead link, and it's never given to anyone again. This is the one exception to a
--   Handle being immutable (CONTEXT.md, Handle), and only an operator can make it;
-- - keeps the Profile from being edited until the operator lifts it, so its Account can't put the
--   content straight back. Its Account is told, as a held List's owner is: the category and the
--   contact address, never the Report's text.
--
-- Quarantine now keeps a Profile from being edited too: an Account the operator has made inert
-- shouldn't be able to change what the Profile page shows any more than its Lists.
--
-- New code: 'CT015' this Profile is held.

-- One row per held Profile; lifting the hold deletes it. `category` is what the Account is told.
create table profile_hold (
    account_id uuid primary key references auth.users (id) on delete cascade,
    category report_category not null,
    report_id uuid,
    created_at timestamptz not null default now()
);

alter table profile_hold enable row level security;
revoke all on profile_hold from anon, authenticated;

-- Every Handle an operator has taken away. No foreign key: it outlives the Account it was taken
-- from, since the point is that nobody gets it again.
create table retired_handle (
    handle text primary key,
    retired_at timestamptz not null default now()
);

alter table retired_handle enable row level security;
revoke all on retired_handle from anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Handles

-- As 20261008180000_profile_and_handle.sql defines it, letting `hold_profile` -- and nothing else
-- -- replace a Handle. The setting is local to `hold_profile`'s transaction, and no client can set
-- it: PostgREST exposes no way to call `set_config`.
create or replace function keep_handle_immutable()
returns trigger
language plpgsql
as $$
begin
    if new.handle is distinct from old.handle
        and current_setting('curatr.replacing_handle', true) is distinct from 'on' then
        raise exception 'a Handle can''t be changed' using errcode = 'CT011';
    end if;
    return new;
end;
$$;

create or replace function is_retired_handle(p_handle text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from retired_handle where handle = p_handle);
$$;

revoke execute on function is_retired_handle(text) from public, anon, authenticated;

-- As 20261008180000_profile_and_handle.sql defines it, never handing out a retired Handle.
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
        select c from (
            select c from handle_candidates(name) c
            union all
            select random_handle() from generate_series(1, 20)
        ) candidates (c)
        where not is_retired_handle(c)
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

-- ---------------------------------------------------------------------------------------------
-- Editing a Profile

create or replace function profile_is_held(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from profile_hold where account_id = p_account_id);
$$;

revoke execute on function profile_is_held(uuid) from public, anon, authenticated;

-- Refuses an Account's edit to its Profile while it's Quarantined ('CT012') or its Profile is held
-- ('CT015'). Statement-level and BEFORE, as `refuse_inert_caller` is, so the app can say why. An
-- operator's own writes carry no Account, so `hold_profile` passes through.
create or replace function refuse_restricted_profile_edit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if account_is_inert(auth.uid()) then
        raise exception 'this Account is in Quarantine' using errcode = 'CT012';
    end if;
    if profile_is_held(auth.uid()) then
        raise exception 'this Profile is held' using errcode = 'CT015';
    end if;
    return null;
end;
$$;

revoke execute on function refuse_restricted_profile_edit() from public, anon, authenticated;

create trigger profile_refuse_restricted_edit before update on profile
    for each statement execute function refuse_restricted_profile_edit();

-- As 20261012160000_report_and_quarantine.sql defines it, with a profile picture's bytes no longer
-- the Account's to write while it's Quarantined or its Profile is held.
create or replace function can_write_photo(object_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select (
        not account_is_inert(auth.uid())
        and (
            exists (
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
            or (
                not profile_is_held(auth.uid())
                and exists (
                    select 1 from profile
                    where picture_photo_id = photo_id_for_object(object_name) and account_id = auth.uid()
                )
            )
        )
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- What the Account is told

-- As 20261012160000_report_and_quarantine.sql defines it, plus `profile_hold: {category} | null`.
create or replace function load_moderation_notices()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select jsonb_build_object(
        'quarantine', (
            select jsonb_build_object('category', q.category)
            from quarantine q
            where q.account_id = auth.uid()
        ),
        'held_lists', coalesce((
            select jsonb_agg(
                jsonb_build_object('list_id', h.list_id, 'category', h.category)
                order by h.created_at, h.list_id
            )
            from list_hold h
            join list l on l.id = h.list_id
            where l.account_id = auth.uid()
        ), '[]'::jsonb),
        'profile_hold', (
            select jsonb_build_object('category', h.category)
            from profile_hold h
            where h.account_id = auth.uid()
        )
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- The operator's actions -- run from the SQL editor, as `postgres`; see docs/operations/moderation.md.

-- Clears a Profile's display name, bio and picture and holds it so, and with `p_replace_handle`
-- swaps its Handle for a random one, retiring the old. Holding a held Profile again records the
-- newer category.
create or replace function hold_profile(
    p_account_id uuid,
    p_category report_category,
    p_report_id uuid default null,
    p_replace_handle boolean default false
)
returns void
language plpgsql
volatile
set search_path = public
as $$
declare
    old_handle text;
    new_handle text;
begin
    select handle into old_handle from profile where account_id = p_account_id;
    if old_handle is null then
        raise exception 'no Profile for Account %', p_account_id using errcode = 'CT010';
    end if;

    insert into profile_hold (account_id, category, report_id)
    values (p_account_id, p_category, p_report_id)
    on conflict (account_id) do update
        set category = excluded.category, report_id = excluded.report_id;

    update profile set display_name = null, bio = null, picture_photo_id = null
    where account_id = p_account_id;

    if p_replace_handle then
        loop
            new_handle := random_handle();
            exit when not exists (select 1 from profile where handle = new_handle)
                and not is_retired_handle(new_handle);
        end loop;

        insert into retired_handle (handle) values (old_handle) on conflict do nothing;
        perform set_config('curatr.replacing_handle', 'on', true);
        update profile set handle = new_handle where account_id = p_account_id;
        perform set_config('curatr.replacing_handle', 'off', true);
    end if;
end;
$$;

revoke execute on function hold_profile(uuid, report_category, uuid, boolean) from public, anon, authenticated;

-- Lets the Account edit its Profile again. Whatever was cleared stays cleared, and a replaced
-- Handle stays replaced.
create or replace function lift_profile_hold(p_account_id uuid)
returns void
language sql
volatile
set search_path = public
as $$
    delete from profile_hold where account_id = p_account_id;
$$;

revoke execute on function lift_profile_hold(uuid) from public, anon, authenticated;
