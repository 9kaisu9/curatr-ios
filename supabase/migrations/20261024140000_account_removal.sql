-- #197: Account Removal (CONTEXT.md; #184). The permanent end of an Account, imposed by Curatr:
-- for one that belongs to someone under the minimum age of 16, or that a Report shows is run by a
-- proscribed organisation.
--
-- - `remove_account` -- the operator's action. It starts as a Quarantine, through
--   `quarantine_account` itself, so every Public List flips Private, others' grants stop working
--   and the Account can change nothing, all from the first moment. Its Voice Entry transcripts are
--   erased there and then, as Account Deletion erases them. Its sessions are kept: signing in
--   doesn't undo it, and a signed-in Account is where it's told.
-- - For 30 days Curatr alone can undo it, with `reverse_account_removal`. `lift_quarantine` refuses
--   a removed Account, so a Removal is never half-undone by the rung below it.
-- - When the 30 days end, `sweep_account_deletions` ends it exactly as Account Deletion ends one:
--   its Lists deleted outright, then the Account.
--
-- The Account is told the reason, not a Report category: an under-16 Removal usually starts from
-- an email, and "Other" would tell it nothing.
--
-- New code: 'CT018' this Account has been removed.

create type account_removal_reason as enum (
    'under_minimum_age',
    'proscribed_organisation'
);

-- One row per removed Account, until it's reversed or the sweep ends the Account. `report_id` is
-- the operator's own pointer back, when a Report started it.
create table account_removal (
    account_id uuid primary key references auth.users (id) on delete cascade,
    reason account_removal_reason not null,
    report_id uuid,
    removed_at timestamptz not null default now()
);

alter table account_removal enable row level security;
revoke all on account_removal from anon, authenticated;

create or replace function account_removal_window()
returns interval
language sql
immutable
as $$
    select interval '30 days';
$$;

create or replace function account_is_removed(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (select 1 from account_removal where account_id = p_account_id);
$$;

revoke execute on function account_is_removed(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Inert Accounts

-- As 20261012220000_account_deletion.sql defines it, saying first that the Account has been
-- removed: it's Quarantined too, but "in Quarantine" would tell it the wrong thing.
create or replace function raise_if_inert(p_account_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
    if account_is_removed(p_account_id) then
        raise exception 'this Account has been removed' using errcode = 'CT018';
    end if;
    if account_is_quarantined(p_account_id) then
        raise exception 'this Account is in Quarantine' using errcode = 'CT012';
    end if;
    if account_is_being_deleted(p_account_id) then
        raise exception 'this Account is being deleted' using errcode = 'CT016';
    end if;
end;
$$;

-- As 20261012220000_account_deletion.sql defines it, dropping a removed Account's transcripts on
-- arrival too: the cloud path answering late, or an offline outbox draining.
create or replace function drop_transcript_of_account_being_deleted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if account_is_being_deleted(new.account_id) or account_is_removed(new.account_id) then
        return null;
    end if;
    return new;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- What the Account is told

-- As 20261012200000_profile_hold.sql defines it, plus `removal: {reason, ends_at} | null`. A
-- removed Account is Quarantined too, so `quarantine` is set alongside it; the app shows the
-- Removal.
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
        ),
        'removal', (
            select jsonb_build_object('reason', r.reason, 'ends_at', r.removed_at + account_removal_window())
            from account_removal r
            where r.account_id = auth.uid()
        )
    );
$$;

-- ---------------------------------------------------------------------------------------------
-- The operator's actions -- run from the SQL editor, as `postgres`; see docs/operations/moderation.md.

-- Starts the 30 days. Answers when they end. Removing a removed Account records the newer reason
-- and keeps the original date.
create or replace function remove_account(
    p_account_id uuid,
    p_reason account_removal_reason,
    p_report_id uuid default null
)
returns timestamptz
language plpgsql
volatile
set search_path = public
as $$
declare
    removed timestamptz;
begin
    if not exists (select 1 from auth.users where id = p_account_id) then
        raise exception 'no Account %', p_account_id using errcode = 'P0002';
    end if;

    -- The Quarantine underneath: what the Account can no longer do, and what others can no longer
    -- reach. Its category is what the Removal reason is closest to.
    perform quarantine_account(
        p_account_id,
        case p_reason when 'proscribed_organisation' then 'illegal' else 'other' end::report_category,
        p_report_id
    );

    insert into account_removal (account_id, reason, report_id)
    values (p_account_id, p_reason, p_report_id)
    on conflict (account_id) do update
        set reason = excluded.reason, report_id = excluded.report_id;

    -- Erased now, not in 30 days, as Account Deletion erases them.
    delete from voice_entry_transcript where account_id = p_account_id;

    select removed_at into removed from account_removal where account_id = p_account_id;
    return removed + account_removal_window();
end;
$$;

revoke execute on function remove_account(uuid, account_removal_reason, uuid) from public, anon, authenticated;

-- A mistaken Removal put right, within the 30 days. Lifts the Quarantine with it: its Lists stay
-- Private, and grants on them work again, as `lift_quarantine` leaves them.
create or replace function reverse_account_removal(p_account_id uuid)
returns void
language plpgsql
volatile
set search_path = public
as $$
begin
    delete from account_removal where account_id = p_account_id;
    if not found then
        raise exception 'Account % has not been removed', p_account_id using errcode = 'P0002';
    end if;
    delete from quarantine where account_id = p_account_id;
end;
$$;

revoke execute on function reverse_account_removal(uuid) from public, anon, authenticated;

-- As 20261012160000_report_and_quarantine.sql defines it, refusing a removed Account: lifting only
-- its Quarantine would leave a Removal still running underneath.
create or replace function lift_quarantine(p_account_id uuid)
returns void
language plpgsql
volatile
set search_path = public
as $$
begin
    if account_is_removed(p_account_id) then
        raise exception 'Account % has been removed: use reverse_account_removal', p_account_id
            using errcode = 'CT018';
    end if;
    delete from quarantine where account_id = p_account_id;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- The 30 days end

-- As 20261012220000_account_deletion.sql defines it, also ending each removed Account whose 30
-- days are over, in the same way: its Lists, outright, then the Account.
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
        select account_id from (
            select account_id, requested_at as since from account_deletion
            where requested_at <= now() - account_deletion_grace_period()
            union
            select account_id, removed_at from account_removal
            where removed_at <= now() - account_removal_window()
        ) d
        group by account_id
        order by min(since)
    loop
        begin
            delete from list where account_id = due;
            delete from auth.users where id = due;
        exception when others then
            raise warning 'Ending Account % failed: %', due, sqlerrm;
        end;
    end loop;
end;
$$;
