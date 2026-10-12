-- #93: a Report, and the moderation ladder above it (CONTEXT.md's Report and Quarantine; #24's
-- resolution, as #31 amended its middle rung).
--
-- - `report` -- the record of one claim. Submitted in the app by anyone who can see the List
--   (`submit_report`), or through a Share Link by anyone at all, Account or not
--   (`submit_share_link_report`). Never readable through the API: not by the Account it concerns,
--   which is what keeps reporting free of retaliation, and not by the reporter either. The table
--   plus the SQL editor is the operator's whole queue (#24: no admin UI in v1).
-- - `list_hold` -- the second rung: an operator forces one Public List Private, and it stays
--   Private until the hold is lifted, so its owner can't undo the remedy with one tap.
-- - `quarantine` -- the third rung, an Account-level state. Applied and lifted only by an
--   operator; nothing here escalates on its own, and nothing here deletes.
--
-- The first rung needs nothing new: an owner deleting an Entry is `delete_entry`.
--
-- How Quarantine bites, all server-side:
--
-- - Every write a Quarantined Account makes to a List or what's in it is refused with 'CT012' by a
--   statement trigger on each table -- Entries in other Accounts' Lists included, creating a List
--   and deleting one included. Refusing by trigger rather than RLS is what lets the app say why:
--   RLS would answer "no such Entry".
-- - `can_view_list`/`can_edit_list` stop honouring anyone's grant or Watch on a Quarantined
--   Account's Lists. The grants stay, so lifting Quarantine brings them back.
-- - Its Public Lists flip Private, which ends each Share Link (`sync_share_link`) and empties its
--   Profile. They stay Private after a lift: going Public again is the owner's call, and makes a
--   new Share Link.
--
-- `account_is_inert` is the one test of "this Account may not write". Account Deletion's grace
-- period (#95) is the same posture and belongs in it too.
--
-- New codes: 'CT012' this Account is in Quarantine; 'CT013' this List is held Private; 'CT014' a
-- Report input that can't be accepted.

create type report_category as enum (
    'sexual_content',
    'violence_or_hate',
    'harassment',
    'illegal',
    'other'
);

-- ---------------------------------------------------------------------------------------------
-- Tables

-- No foreign keys: a Report outlives what it's about. The List may be deleted, by its owner or by
-- Account Deletion, while the Report is still being dealt with -- and "this Account keeps getting
-- reported" is read off `subject_account_id` long after.
--
-- `subject_account_id` is the reported List's owner when the Report arrived. An Entry carries no
-- authorship, so that's who answers for it.
create table report (
    id uuid primary key default gen_random_uuid(),
    category report_category not null,
    -- Trimmed and checked by `checked_report_details`, which answers 'CT014' before this would.
    details text not null check (details = btrim(details) and char_length(details) between 1 and 5000),
    list_id uuid not null,
    -- Null for a Report on the List as a whole.
    entry_id uuid,
    subject_account_id uuid not null,
    -- The Share Link it came through, or null for one sent in the app.
    share_link_token text,
    -- Null for a visitor with no Account.
    reporter_account_id uuid,
    -- Asked for on the confirmation, with its reason (DSA Article 16): so we can say what we
    -- decided.
    reporter_email text,
    created_at timestamptz not null default now(),
    resolved_at timestamptz
);

create index report_subject_account_id_idx on report (subject_account_id);

alter table report enable row level security;
revoke all on report from anon, authenticated;

-- One row per Quarantined Account; lifting Quarantine deletes it. `category` is what the Account
-- is told -- never the Report's text. `report_id` is the operator's own pointer back.
create table quarantine (
    account_id uuid primary key references auth.users (id) on delete cascade,
    category report_category not null,
    report_id uuid,
    created_at timestamptz not null default now()
);

alter table quarantine enable row level security;
revoke all on quarantine from anon, authenticated;

-- One row per List an operator holds Private.
create table list_hold (
    list_id uuid primary key references list (id) on delete cascade,
    category report_category not null,
    report_id uuid,
    created_at timestamptz not null default now()
);

alter table list_hold enable row level security;
revoke all on list_hold from anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Inert Accounts

-- Whether an Account may not write: today, whether it's Quarantined.
create or replace function account_is_inert(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from quarantine where account_id = p_account_id);
$$;

revoke execute on function account_is_inert(uuid) from public, anon, authenticated;

create or replace function list_owner_is_inert(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select account_is_inert(l.account_id) from list l where l.id = target_list_id), false);
$$;

revoke execute on function list_owner_is_inert(uuid) from public, anon, authenticated;

-- Refuses the whole statement when the Account making it is inert. Statement-level and BEFORE, so
-- it answers even a write RLS would have filtered down to nothing. An operator's own writes carry
-- no Account at all, so the Quarantine flip below passes through.
create or replace function refuse_inert_caller()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if account_is_inert(auth.uid()) then
        raise exception 'this Account is in Quarantine' using errcode = 'CT012';
    end if;
    return null;
end;
$$;

revoke execute on function refuse_inert_caller() from public, anon, authenticated;

-- Everything a List is and holds. Not `list_grant` (revoking a grant takes Sharing away, and
-- claiming one is being granted, not granting) and not `watch`: neither is writing content.
create trigger list_refuse_inert_caller before insert or update or delete on list
    for each statement execute function refuse_inert_caller();
create trigger field_refuse_inert_caller before insert or update or delete on field
    for each statement execute function refuse_inert_caller();
create trigger field_option_refuse_inert_caller before insert or update or delete on field_option
    for each statement execute function refuse_inert_caller();
create trigger entry_refuse_inert_caller before insert or update or delete on entry
    for each statement execute function refuse_inert_caller();
create trigger field_value_refuse_inert_caller before insert or update or delete on field_value
    for each statement execute function refuse_inert_caller();
create trigger photo_refuse_inert_caller before insert or update or delete on photo
    for each statement execute function refuse_inert_caller();
-- Insert only: creating a grant-link is granting, but claiming one -- which marks it claimed -- is
-- being granted.
create trigger grant_link_refuse_inert_caller before insert on grant_link
    for each statement execute function refuse_inert_caller();
create trigger share_link_refuse_inert_caller before insert or update or delete on share_link
    for each statement execute function refuse_inert_caller();

-- A held List stays Private, whoever asks, until an operator lifts the hold.
create or replace function refuse_publishing_held_list()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if new.visibility = 'public' and exists (select 1 from list_hold where list_id = new.id) then
        raise exception 'List % is held Private', new.id using errcode = 'CT013';
    end if;
    return new;
end;
$$;

revoke execute on function refuse_publishing_held_list() from public, anon, authenticated;

create trigger list_refuse_publishing_held_list
    before update of visibility on list
    for each row
    execute function refuse_publishing_held_list();

-- ---------------------------------------------------------------------------------------------
-- Access, as 20261008120000_sharing_grants_and_watch.sql defines it, with nobody's grant or Watch
-- reaching a Quarantined Account's Lists. The owner still reads them; writing is the triggers'.

create or replace function can_view_list(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select owns_list(target_list_id)
        or (
            not list_owner_is_inert(target_list_id)
            and (
                exists (
                    select 1 from list_grant g
                    where g.list_id = target_list_id and g.account_id = auth.uid()
                )
                or exists (
                    select 1
                    from watch w
                    join share_link s on s.list_id = w.list_id and s.token = w.share_link_token
                    where w.list_id = target_list_id and w.account_id = auth.uid()
                )
            )
        );
$$;

create or replace function can_edit_list(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select owns_list(target_list_id)
        or (
            not list_owner_is_inert(target_list_id)
            and exists (
                select 1 from list_grant g
                where g.list_id = target_list_id and g.account_id = auth.uid() and g.permission = 'edit'
            )
        );
$$;

-- As 20261008200000_profile_picture_and_bio.sql defines it, with a Quarantined Account writing
-- no Photo's bytes -- in its own Lists or anyone else's -- since Storage has no statement trigger
-- to refuse it. Its profile picture stays its own to change.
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
        )
    )
    or exists (
        select 1 from profile
        where picture_photo_id = photo_id_for_object(object_name) and account_id = auth.uid()
    );
$$;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, with a Quarantined owner's links
-- opening nothing: an unclaimed grant-link would otherwise show the List to anyone holding it.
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
        or list_owner_is_inert(link.list_id)
        or (link.claimed_by = auth.uid() and not can_view_list(link.list_id))
        or (link.claimed_by is distinct from auth.uid()
            and (link.claimed_at is not null or link.expires_at <= now())) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    return shared_list_preview(link.list_id, link.permission);
end;
$$;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, refusing a Quarantined owner's links
-- the same way.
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

    if list_owner_is_inert(link.list_id) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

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

-- As 20261008200000_profile_picture_and_bio.sql defines it, with a Quarantined Account's Profile
-- showing what it would for one with no Public Lists -- including the ones it holds an edit grant
-- on, which are otherwise still Public. Nothing else differs, so nothing says why.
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
              and not account_is_inert(target.account_id)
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

-- ---------------------------------------------------------------------------------------------
-- Submitting a Report

-- A Report needs the reporter's account of the problem; a few thousand characters is far more than
-- one takes.
create or replace function checked_report_details(p_details text)
returns text
language plpgsql
immutable
as $$
begin
    if p_details is null or btrim(p_details) = '' then
        raise exception 'a Report needs an account of the problem' using errcode = 'CT014';
    end if;
    if char_length(p_details) > 5000 then
        raise exception 'a Report''s account of the problem is at most 5000 characters' using errcode = 'CT014';
    end if;
    return btrim(p_details);
end;
$$;

-- In the app: anyone who can see the List may report it, or one of its live Entries. 'CT002' for a
-- List the caller can't see, worded as every owner-only List RPC's, so a probe learns nothing.
-- 'CT005' for an Entry that isn't a live one of that List. Returns the Report's id, which is what
-- `add_report_email` takes.
create or replace function submit_report(
    p_list_id uuid,
    p_entry_id uuid,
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
    if not can_view_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    if p_entry_id is not null and not exists (
        select 1 from entry where id = p_entry_id and list_id = p_list_id and deleted_at is null
    ) then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;

    select account_id into subject from list where id = p_list_id;

    insert into report (category, details, list_id, entry_id, subject_account_id, reporter_account_id)
    values (p_category, checked_report_details(p_details), p_list_id, p_entry_id, subject, auth.uid())
    returning id into report_id;

    return report_id;
end;
$$;

revoke execute on function submit_report(uuid, uuid, report_category, text) from public, anon;
grant execute on function submit_report(uuid, uuid, report_category, text) to authenticated;

-- Through a Share Link, by anyone holding it, with or without an Account: the token is what proves
-- they can see the List. Every way the token or Entry fails to reach anything is 'CT010', the dead
-- Share Link's one answer.
create or replace function submit_share_link_report(
    p_token text,
    p_entry_id uuid,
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
    target list;
    report_id uuid;
begin
    select l.* into target
    from share_link s
    join list l on l.id = s.list_id
    where s.token = p_token;

    if target.id is null or (p_entry_id is not null and not exists (
        select 1 from entry where id = p_entry_id and list_id = target.id and deleted_at is null
    )) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    insert into report (
        category, details, list_id, entry_id, subject_account_id, share_link_token, reporter_account_id
    )
    values (
        p_category, checked_report_details(p_details), target.id, p_entry_id, target.account_id,
        p_token, auth.uid()
    )
    returning id into report_id;

    return report_id;
end;
$$;

revoke execute on function submit_share_link_report(text, uuid, report_category, text) from public;
grant execute on function submit_share_link_report(text, uuid, report_category, text) to anon, authenticated;

-- The confirmation's email address, so the reporter can be told what was decided. Given once, on a
-- Report under a day old: the id is the reporter's proof it's theirs, and a Report that already has
-- an address answers as one that doesn't exist ('CT010'), so no one can redirect someone else's.
create or replace function add_report_email(p_report_id uuid, p_email text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    email text := btrim(p_email);
    updated_id uuid;
begin
    if email is null or char_length(email) > 254 or email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
        raise exception 'that is not an email address' using errcode = 'CT014';
    end if;

    update report
    set reporter_email = email
    where id = p_report_id
      and reporter_email is null
      and created_at > now() - interval '1 day'
    returning id into updated_id;

    if updated_id is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;
end;
$$;

revoke execute on function add_report_email(uuid, text) from public;
grant execute on function add_report_email(uuid, text) to anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- What the owner is told

-- The caller's own moderation state, for the app's banners: `{quarantine: {category} | null,
-- held_lists: [{list_id, category}]}`. Only ever the category -- the Report's text could identify
-- who sent it.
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
        ), '[]'::jsonb)
    );
$$;

revoke execute on function load_moderation_notices() from public, anon;
grant execute on function load_moderation_notices() to authenticated;

-- ---------------------------------------------------------------------------------------------
-- The operator's actions
--
-- Run from the SQL editor, as `postgres`; no client role may call any of them. See
-- docs/operations/moderation.md for when each applies.

-- The second rung: forces one Public List Private and holds it there. 'CT009' for a List that's
-- already Private -- it has no Share Link to sever, so moderating it has nowhere to go but
-- Quarantine (CONTEXT.md).
create or replace function hold_list_private(
    p_list_id uuid,
    p_category report_category,
    p_report_id uuid default null
)
returns void
language plpgsql
volatile
set search_path = public
as $$
begin
    if not exists (select 1 from list where id = p_list_id and visibility = 'public') then
        raise exception 'List % is Private and has no Share Link', p_list_id using errcode = 'CT009';
    end if;

    insert into list_hold (list_id, category, report_id)
    values (p_list_id, p_category, p_report_id);

    update list set visibility = 'private' where id = p_list_id;
end;
$$;

revoke execute on function hold_list_private(uuid, report_category, uuid) from public, anon, authenticated;

-- Lets the owner make the List Public again. It stays Private until they do.
create or replace function lift_list_hold(p_list_id uuid)
returns void
language sql
volatile
set search_path = public
as $$
    delete from list_hold where list_id = p_list_id;
$$;

revoke execute on function lift_list_hold(uuid) from public, anon, authenticated;

-- The third rung. Quarantining an Account already in Quarantine just records the newer category.
create or replace function quarantine_account(
    p_account_id uuid,
    p_category report_category,
    p_report_id uuid default null
)
returns void
language plpgsql
volatile
set search_path = public
as $$
begin
    insert into quarantine (account_id, category, report_id)
    values (p_account_id, p_category, p_report_id)
    on conflict (account_id) do update
        set category = excluded.category, report_id = excluded.report_id;

    update list set visibility = 'private'
    where account_id = p_account_id and visibility = 'public';
end;
$$;

revoke execute on function quarantine_account(uuid, report_category, uuid) from public, anon, authenticated;

-- Reversible, and only by Curatr. The Account's Lists stay Private; grants on them work again.
create or replace function lift_quarantine(p_account_id uuid)
returns void
language sql
volatile
set search_path = public
as $$
    delete from quarantine where account_id = p_account_id;
$$;

revoke execute on function lift_quarantine(uuid) from public, anon, authenticated;
