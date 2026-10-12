-- #95: Account Deletion (CONTEXT.md; ADR-0007).
--
-- - `request_account_deletion` -- the Account asks. Its Voice Entry transcripts are erased there
--   and then, every session it has is ended, and a 30-day grace period starts.
-- - During the grace period the Account is inert, as a Quarantined one is: `account_is_inert` now
--   covers both, so every write it makes to a List or its Profile is refused, by the same
--   statement triggers, with 'CT016' rather than Quarantine's 'CT012'. Unlike Quarantine, nothing
--   it owns stops working for anyone else: grants, Watches, Share Links and its Profile's Lists all
--   carry on, since nothing has been removed yet. So the checks that cut others off from a
--   Quarantined Account's Lists now ask `account_is_quarantined` instead.
-- - Signing in again, by any method on any device, cancels it: GoTrue records every sign-in as a
--   new row in `auth.sessions`, and a trigger there clears the request. Ending every session at
--   request time is what makes returning mean signing in.
-- - `sweep_account_deletions`, run by pg_cron every hour, deletes every List an Account owns once
--   its window has closed -- the same outright deletion as `delete_list` (ADR-0009), cascades,
--   Photo purges and Watchers' dead tiles included -- and then the Account itself. Everything else
--   keyed to the Account cascades from `auth.users`. Entries it added to other Accounts' Lists stay:
--   Curatr records no authorship on them.
--
-- `appAccountToken` (#92) has no column yet. Whatever stores it must cascade from `auth.users`, as
-- everything here does, so nothing is kept to reconcile a late App Store notification against;
-- account_deletion.test.sql fails for any reference to an Account that doesn't.
--
-- New code: 'CT016' this Account is being deleted.

create table account_deletion (
    account_id uuid primary key references auth.users (id) on delete cascade,
    requested_at timestamptz not null default now()
);

alter table account_deletion enable row level security;
revoke all on account_deletion from anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Inert Accounts

create or replace function account_is_quarantined(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from quarantine where account_id = p_account_id);
$$;

revoke execute on function account_is_quarantined(uuid) from public, anon, authenticated;

create or replace function account_is_being_deleted(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from account_deletion where account_id = p_account_id);
$$;

revoke execute on function account_is_being_deleted(uuid) from public, anon, authenticated;

-- As 20261012160000_report_and_quarantine.sql defines it: whether an Account may not write. Now
-- Quarantined, or in Account Deletion's grace period.
create or replace function account_is_inert(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select account_is_quarantined(p_account_id) or account_is_being_deleted(p_account_id);
$$;

-- As 20261012160000_report_and_quarantine.sql defines it, but asking only about Quarantine: this is
-- what stops others' grants, Watches and grant-links reaching a List, and an Account being deleted
-- keeps everything it owns working until the window closes.
create or replace function list_owner_is_inert(target_list_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((select account_is_quarantined(l.account_id) from list l where l.id = target_list_id), false);
$$;

-- Refuses an inert Account, saying which of the two it is: 'CT012' Quarantined, 'CT016' being
-- deleted.
create or replace function raise_if_inert(p_account_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
    if account_is_quarantined(p_account_id) then
        raise exception 'this Account is in Quarantine' using errcode = 'CT012';
    end if;
    if account_is_being_deleted(p_account_id) then
        raise exception 'this Account is being deleted' using errcode = 'CT016';
    end if;
end;
$$;

revoke execute on function raise_if_inert(uuid) from public, anon, authenticated;

-- As 20261012160000_report_and_quarantine.sql defines it, saying which of the two it is.
create or replace function refuse_inert_caller()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    perform raise_if_inert(auth.uid());
    return null;
end;
$$;

-- As 20261012200000_profile_hold.sql defines it, saying which it is the same way.
create or replace function refuse_restricted_profile_edit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    perform raise_if_inert(auth.uid());
    if profile_is_held(auth.uid()) then
        raise exception 'this Profile is held' using errcode = 'CT015';
    end if;
    return null;
end;
$$;

-- As 20261012160000_report_and_quarantine.sql defines it, hiding only a Quarantined Account's
-- Lists: an Account being deleted keeps showing its Public ones until they're gone.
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

-- ---------------------------------------------------------------------------------------------
-- Requesting, and returning

create or replace function account_deletion_grace_period()
returns interval
language sql
immutable
as $$
    select interval '30 days';
$$;

-- Always available, Quarantined or not (ADR-0007: nothing may block it). Answers when the window
-- closes. Asking again while it's pending keeps the original date.
create or replace function request_account_deletion()
returns timestamptz
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    caller uuid := auth.uid();
    requested timestamptz;
begin
    if caller is null then
        raise exception 'only an Account can be deleted' using errcode = '42501';
    end if;

    insert into account_deletion (account_id) values (caller)
    on conflict (account_id) do nothing;

    select requested_at into requested from account_deletion where account_id = caller;

    -- Erased now, not in 30 days: there's no in-app way to undo this anyway.
    delete from voice_entry_transcript where account_id = caller;

    -- Signed out everywhere, refresh tokens with them, so no device carries on as this Account;
    -- the access token in hand lapses within the hour, inert meanwhile. Returning is signing in.
    delete from auth.sessions where user_id = caller;

    return requested + account_deletion_grace_period();
end;
$$;

revoke execute on function request_account_deletion() from public, anon;
grant execute on function request_account_deletion() to authenticated;

-- A transcript arriving during the grace period -- the cloud path answering late, or the device's
-- offline outbox draining on an access token not yet lapsed -- is erased on arrival. Dropped
-- rather than refused, so the outbox forgets it rather than retrying it forever.
create or replace function drop_transcript_of_account_being_deleted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if account_is_being_deleted(new.account_id) then
        return null;
    end if;
    return new;
end;
$$;

revoke execute on function drop_transcript_of_account_being_deleted() from public, anon, authenticated;

create trigger voice_entry_transcript_drop_if_being_deleted
    before insert on voice_entry_transcript
    for each row
    execute function drop_transcript_of_account_being_deleted();

-- Returning is signing in again: every sign-in writes a session.
create or replace function cancel_account_deletion_on_sign_in()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    delete from public.account_deletion where account_id = new.user_id;
    return new;
end;
$$;

revoke execute on function cancel_account_deletion_on_sign_in() from public, anon, authenticated;

create trigger cancel_account_deletion_on_sign_in
    after insert on auth.sessions
    for each row
    execute function public.cancel_account_deletion_on_sign_in();

-- ---------------------------------------------------------------------------------------------
-- The window closes

-- Each due Account: its Lists, outright, then the Account. Run as `postgres` by pg_cron, with no
-- Account of its own, so the inert-caller triggers let it through. One Account failing -- a Photo
-- purge that can't be sent, say -- rolls back only that Account, which the next run tries again.
create or replace function sweep_account_deletions()
returns void
language plpgsql
volatile
set search_path = public
as $$
declare
    due uuid;
begin
    for due in
        select account_id from account_deletion
        where requested_at <= now() - account_deletion_grace_period()
        order by requested_at
    loop
        begin
            delete from list where account_id = due;
            delete from auth.users where id = due;
        exception when others then
            raise warning 'Account Deletion of % failed: %', due, sqlerrm;
        end;
    end loop;
end;
$$;

revoke execute on function sweep_account_deletions() from public, anon, authenticated;

select cron.schedule('sweep-account-deletions', '17 * * * *', 'select public.sweep_account_deletions()');
