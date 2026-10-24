-- #197's Report flow (#189): the intimate image Report (UK Online Safety Act s.20A, s.10(3A); the
-- launch-territory research, checklist 7a). A Report on one Entry, by the person it shows or someone
-- acting for them, carrying the s.20A declarations and a contact address. CONTEXT.md, Report.
--
-- - `report` gains the declarations: who the reporter is to the person shown (`subject_role`) and
--   when they declared the rest (`declared_at`). A check keeps every intimate image Report complete:
--   an Entry, both declarations and an email address.
-- - `entry_hold` -- an Entry hidden from everyone but its List's owner. An intimate image Report
--   places one the moment it arrives, so the content is down well inside the 48 hours whether or not
--   anyone is at a desk. Reversible, by an operator, as every other moderation remedy is.
-- - A held Entry, its Field values and its Photos are gone from every way anyone but the owner
--   reaches them: RLS (`entry_select`, `can_view_entry`), `load_entries` (which Share Link and
--   grant-link previews run as definer), `can_view_photo`, and `list_preview_photo_ids`, which every
--   web Photo signer goes through. The owner still sees it, marked `held`.
-- - `submit_intimate_image_report` (in the app) and `submit_web_intimate_image_report` (the Worker,
--   through `submit-web-report`). Neither is ever dropped by the web Report limits. Over the hourly
--   limit -- per IP on the web, per Account in the app -- a Report is still recorded but places no
--   hold, so nobody can hide Entries in bulk with false Reports.
--
-- New code: none; a Report input that can't be accepted stays 'CT014'.

alter table report
    add column subject_role text check (subject_role in ('subject', 'acting_for_subject')),
    add column declared_at timestamptz,
    add constraint report_intimate_image_complete check (
        category <> 'intimate_image'
        or (
            entry_id is not null
            and reporter_email is not null
            and subject_role is not null
            and declared_at is not null
        )
    );

-- One row per held Entry; lifting the hold deletes it. `report_id` is what placed it.
create table entry_hold (
    entry_id uuid primary key references entry (id) on delete cascade,
    report_id uuid,
    created_at timestamptz not null default now()
);

alter table entry_hold enable row level security;
revoke all on entry_hold from anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Hiding a held Entry

create or replace function entry_is_held(p_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from entry_hold where entry_id = p_entry_id);
$$;

-- Callable by clients, as `entry_json` asks it in the caller's name. It says nothing a caller can
-- use: only the owner can still see a held Entry to ask about.
revoke execute on function entry_is_held(uuid) from public;
grant execute on function entry_is_held(uuid) to anon, authenticated;

-- Whether the caller may not see this Entry because it's held: everyone but its List's owner.
create or replace function entry_hidden_from_caller(p_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select entry_is_held(p_entry_id) and not owns_entry(p_entry_id);
$$;

-- Callable by clients, as `can_view_entry` is: RLS asks it in the caller's name.
revoke execute on function entry_hidden_from_caller(uuid) from public;
grant execute on function entry_hidden_from_caller(uuid) to anon, authenticated;

-- As 20261008120000_sharing_grants_and_watch.sql defines it, never a held Entry but to its owner:
-- this is what Field value and Photo RLS ask.
create or replace function can_view_entry(target_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select can_view_list(e.list_id) from entry e where e.id = target_entry_id), false)
        and not entry_hidden_from_caller(target_entry_id);
$$;

drop policy entry_select on entry;

create policy entry_select on entry
    for select
    using (can_view_list(list_id) and not entry_hidden_from_caller(id));

-- As 20261002140000_load_recent_entries.sql defines it, filtering a held Entry itself: RLS covers
-- the app's own call, but Share Link and grant-link previews call this as definer.
create or replace function load_entries(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(jsonb_agg(entry_json(e) order by e.created_at desc, e.id), '[]'::jsonb)
    from entry e
    where e.list_id = p_list_id and e.deleted_at is null and not entry_hidden_from_caller(e.id);
$$;

-- As 20261024120000_favorite.sql defines it, plus `held`, so the owner -- the only one who still
-- sees a held Entry -- can be told.
alter function entry_json(entry) rename to entry_json_without_hold;

create function entry_json(p_entry entry)
returns jsonb
language sql
stable
set search_path = public
as $$
    select entry_json_without_hold(p_entry)
        || jsonb_build_object('held', entry_is_held(p_entry.id));
$$;

-- As 20261008200000_profile_picture_and_bio.sql defines it, never a held Entry's Photo but to its
-- owner.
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
          and not entry_hidden_from_caller(e.id)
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

-- As 20261015140000_link_preview_photo_signing.sql defines it, never signing a held Entry's Photo.
-- Its callers run with no Account, so no held Photo is ever signed for the web.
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
      and not entry_hidden_from_caller(e.id)
    union
    select list_icon_photo_id(l.icon)
    from list l
    where l.id = p_list_id
      and list_icon_photo_id(l.icon) = any(p_photo_ids);
$$;

-- ---------------------------------------------------------------------------------------------
-- Submitting one

-- The address a Report's reporter can be reached at, as `add_report_email` checks it.
create or replace function checked_report_email(p_email text)
returns text
language plpgsql
immutable
as $$
declare
    email text := btrim(p_email);
begin
    if email is null or char_length(email) > 254 or email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
        raise exception 'that is not an email address' using errcode = 'CT014';
    end if;
    return email;
end;
$$;

-- The s.20A declarations: the content is intimate image content, the reporter is the person shown
-- or acting for them, and the Report is made in good faith and true to the best of their knowledge.
-- The app and the web form ask each; `p_declared` is the reporter confirming all three.
create or replace function checked_intimate_image_declaration(p_subject_role text, p_declared boolean)
returns void
language plpgsql
immutable
as $$
begin
    if p_subject_role is null or p_subject_role not in ('subject', 'acting_for_subject') then
        raise exception 'say whether you are the person shown or acting for them' using errcode = 'CT014';
    end if;
    if p_declared is not true then
        raise exception 'an intimate image Report needs its declarations' using errcode = 'CT014';
    end if;
end;
$$;

-- An account of the problem is optional here: the declarations and the Entry already say what it is.
create or replace function checked_intimate_image_details(p_details text)
returns text
language sql
immutable
as $$
    select case
        when p_details is null or btrim(p_details) = '' then 'No details given.'
        else checked_report_details(p_details)
    end;
$$;

-- Whether this reporter has sent enough intimate image Reports this hour that another shouldn't hide
-- anything by itself. Counted per IP on the web, per Account in the app, against the same hourly
-- limit as other web Reports.
create or replace function intimate_image_hold_over_limit(p_reporter_ip inet, p_reporter_account_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    config app_config;
begin
    perform pg_advisory_xact_lock(hashtextextended(
        'intimate_image:' || coalesce(host(p_reporter_ip), p_reporter_account_id::text), 0));

    select * into config from app_config limit 1;

    return (
        select count(*) from report
        where category = 'intimate_image'
          and created_at > now() - interval '1 hour'
          and (reporter_ip = p_reporter_ip or reporter_account_id = p_reporter_account_id)
    ) >= config.web_report_hourly_limit_per_ip;
end;
$$;

revoke execute on function intimate_image_hold_over_limit(inet, uuid) from public, anon, authenticated;

-- Records it, holds the Entry unless the limit says not to, and answers the Report's id.
create or replace function record_intimate_image_report(
    p_list_id uuid,
    p_entry_id uuid,
    p_subject_account_id uuid,
    p_subject_role text,
    p_email text,
    p_details text,
    p_share_link_token text,
    p_reporter_ip inet
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    over_limit boolean := intimate_image_hold_over_limit(p_reporter_ip, auth.uid());
    report_id uuid;
begin
    insert into report (
        category, details, list_id, entry_id, subject_account_id, share_link_token,
        reporter_account_id, reporter_email, reporter_ip, subject_role, declared_at
    )
    values (
        'intimate_image', checked_intimate_image_details(p_details), p_list_id, p_entry_id,
        p_subject_account_id, p_share_link_token, auth.uid(), checked_report_email(p_email),
        p_reporter_ip, p_subject_role, now()
    )
    returning id into report_id;

    if not over_limit then
        insert into entry_hold (entry_id, report_id) values (p_entry_id, report_id)
        on conflict (entry_id) do nothing;
    end if;

    return report_id;
end;
$$;

revoke execute on function record_intimate_image_report(uuid, uuid, uuid, text, text, text, text, inet) from public, anon, authenticated;

-- In the app: anyone who can see the Entry. 'CT002' / 'CT005' as `submit_report` answers them.
create or replace function submit_intimate_image_report(
    p_list_id uuid,
    p_entry_id uuid,
    p_subject_role text,
    p_declared boolean,
    p_email text,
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
begin
    if not can_view_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;
    if not exists (
        select 1 from entry
        where id = p_entry_id and list_id = p_list_id and deleted_at is null
          and not entry_hidden_from_caller(id)
    ) then
        raise exception 'no Entry % for this Account', p_entry_id using errcode = 'CT005';
    end if;

    perform checked_intimate_image_declaration(p_subject_role, p_declared);
    select account_id into subject from list where id = p_list_id;

    return record_intimate_image_report(
        p_list_id, p_entry_id, subject, p_subject_role, p_email, p_details, null, null
    );
end;
$$;

revoke execute on function submit_intimate_image_report(uuid, uuid, text, boolean, text, text) from public, anon;
grant execute on function submit_intimate_image_report(uuid, uuid, text, boolean, text, text) to authenticated;

-- Through a Share Link, for a visitor the Worker vouches for: 'CT010' for a token or Entry that
-- reaches nothing, as `submit_web_share_link_report` answers it. Never dropped.
create or replace function submit_web_intimate_image_report(
    p_token text,
    p_entry_id uuid,
    p_subject_role text,
    p_declared boolean,
    p_email text,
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
    target list;
begin
    select l.* into target
    from share_link s
    join list l on l.id = s.list_id
    where s.token = p_token;

    if target.id is null or not exists (
        select 1 from entry
        where id = p_entry_id and list_id = target.id and deleted_at is null
          and not entry_hidden_from_caller(id)
    ) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    perform checked_intimate_image_declaration(p_subject_role, p_declared);

    return record_intimate_image_report(
        target.id, p_entry_id, target.account_id, p_subject_role, p_email, p_details, p_token, p_reporter_ip
    );
end;
$$;

revoke execute on function submit_web_intimate_image_report(text, uuid, text, boolean, text, text, inet) from public, anon, authenticated;
grant execute on function submit_web_intimate_image_report(text, uuid, text, boolean, text, text, inet) to service_role;

-- ---------------------------------------------------------------------------------------------
-- The operator's actions -- run from the SQL editor, as `postgres`; see docs/operations/moderation.md.

-- A Report that turns out not to be intimate image content, or not from the person shown or someone
-- acting for them (s.10(3B)): the Entry is seen again by everyone who could see it before.
create or replace function lift_entry_hold(p_entry_id uuid)
returns void
language sql
volatile
set search_path = public
as $$
    delete from entry_hold where entry_id = p_entry_id;
$$;

revoke execute on function lift_entry_hold(uuid) from public, anon, authenticated;

-- An Entry an operator holds without an intimate image Report: the same hide, by hand.
create or replace function hold_entry(p_entry_id uuid, p_report_id uuid default null)
returns void
language sql
volatile
set search_path = public
as $$
    insert into entry_hold (entry_id, report_id) values (p_entry_id, p_report_id)
    on conflict (entry_id) do nothing;
$$;

revoke execute on function hold_entry(uuid, uuid) from public, anon, authenticated;
