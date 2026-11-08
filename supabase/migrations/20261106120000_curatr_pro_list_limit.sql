-- #249: the List limit (ADR-0014). An Account without Curatr Pro may own `list_limit` Lists; with
-- it there is no List limit. Billing grace counts as subscribed, because `account_is_subscribed()`
-- is the one definition of "active", as it is for Voice Entry.
--
-- The number lives in data beside `entry_cap`, so changing it needs no app update. It only ever
-- stops a List being created: nothing an Account already owns is deleted or locked, whether the
-- subscription lapses or the number is lowered. Only Lists the Account owns count -- Private or
-- Public -- never ones it Watches or holds a grant on, and a deleted List is gone outright
-- (20261012120000_delete_list.sql), so it stops counting at once.
--
-- New code: 'CT022', a List over the List limit.
alter table app_config add column list_limit integer not null default 5;

-- A trigger rather than a check in `create_list`, so every route that inserts a `list` row is held
-- to it -- `create_list`, and a direct insert through `list_insert_own` -- the way
-- `check_entry_cap()` holds every route to the Entry ceiling. 'CT022' is the contract
-- `SchemaRepositoryError.listLimitReached` maps from; the app's own check before
-- Create List is only advisory.
--
-- The advisory lock serialises one Account's List creations, so two at once can't both see room
-- for one more.
create or replace function check_list_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    limit_count integer;
    owned_count integer;
begin
    if account_is_subscribed(new.account_id) then
        return new;
    end if;

    perform pg_advisory_xact_lock(hashtext('list_limit'), hashtext(new.account_id::text));

    select list_limit into limit_count from app_config limit 1;

    select count(*) into owned_count from list where account_id = new.account_id;

    if owned_count >= limit_count then
        raise exception 'list_limit_reached' using errcode = 'CT022';
    end if;

    return new;
end;
$$;

create trigger list_limit_before_insert
    before insert on list
    for each row
    execute function check_list_limit();

-- The app's own read, for showing the paywall before Create List rather than after: the limit, or
-- null when the calling Account has no List limit, and how many Lists it owns. Advisory only; the
-- trigger above is what holds. No Account, nothing.
create or replace function my_list_allowance()
returns table (list_limit integer, owned integer)
language sql
stable
security definer
set search_path = public
as $$
    select
        case when account_is_subscribed(auth.uid()) then null else app_config.list_limit end,
        (select count(*)::integer from list where account_id = auth.uid())
    from app_config
    where auth.uid() is not null
    limit 1;
$$;

revoke execute on function my_list_allowance() from public, anon;
grant execute on function my_list_allowance() to authenticated;
