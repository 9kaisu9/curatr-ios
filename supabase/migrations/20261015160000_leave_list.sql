-- Leaving a List, and stopping Watching one, while it still works. Until now a Watched List left
-- someone's app only once it had died, as a dead tile they dismissed.
--
-- - `leave_list` gives up the caller's named grant on a List along with their Watch of it. For a
--   List reached through its Share Link, there's no grant, so it only stops the Watch: what the app
--   calls Stop Watching. For one reached through a grant-link, it's Leave List: coming back takes a
--   new invite.
-- - `load_watched_lists` says which Watched Lists came through a grant (`invited`), so the app can
--   offer the right one.
-- - `claim_grant_link` no longer puts a Watch back for a link its caller claimed once they no
--   longer hold the grant -- after leaving, or after the owner revoked it. That retry path is for
--   a claim whose answer was lost, and for someone who dismissed the List but kept their access.

-- Removes the caller's own grant on the List, if any, and their Watch of it, leaving everyone
-- else's alone. Leaving one already left, or never joined, succeeds, so a retried leave doesn't
-- report a failure; the owner, who holds neither, changes nothing. Not refused to a Quarantined
-- caller: giving up access is never something to hold anyone to.
create or replace function leave_list(p_list_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    delete from list_grant where list_id = p_list_id and account_id = auth.uid();
    delete from watch where list_id = p_list_id and account_id = auth.uid();
end;
$$;

revoke execute on function leave_list(uuid) from public, anon;
grant execute on function leave_list(uuid) to authenticated;

-- As 20261008200000_profile_picture_and_bio.sql defines it, plus whether each live Watched List is
-- reached through the caller's named grant. A dead tile says nothing either way, as it says nothing
-- else about why it died.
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
                end,
                'owner', case when l.id is not null then profile_summary(l.account_id) end,
                'invited', case when l.id is not null then exists (
                    select 1 from list_grant g where g.list_id = l.id and g.account_id = auth.uid()
                ) end
            )
            order by w.created_at desc, w.list_id
        ),
        '[]'::jsonb
    )
    from watch w
    left join list l on l.id = w.list_id
    where w.account_id = auth.uid();
$$;

-- As 20261012160000_report_and_quarantine.sql defines it, with a claimed link's retry refused once
-- its caller no longer holds the grant it gave.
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
        if not exists (select 1 from list_grant where list_id = link.list_id and account_id = caller) then
            raise exception 'no such link' using errcode = 'CT010';
        end if;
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
