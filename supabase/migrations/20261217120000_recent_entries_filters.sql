-- Recent Entries' Sort & Filter (#300). As 20261002140000_load_recent_entries.sql defines it, plus
-- filters that narrow the Account's Entries *before* the limit cuts them down, so "only Wines"
-- returns Wines' most recently changed Entries rather than whichever of them made the Account-wide
-- cut. Every filter left at its default narrows nothing, so a call with only `p_limit` (home, and
-- an app predating #300) gets exactly what it always did. Sorting stays on the phone.
--
-- Also carries `added_at`, as `load_entries` does for a List's owner: every Entry here is the
-- caller's own, and Recent Entries can sort by it. And it leaves out the Rating of an Entry in a
-- List with Ratings off, which Recent Entries would otherwise show and sort by.
drop function load_recent_entries(integer);

create function load_recent_entries(
    p_limit integer,
    -- Only Entries in these Lists; null for every List the Account owns.
    p_list_ids uuid[] default null,
    p_favorites_only boolean default false,
    -- Only Entries added or changed at or after this moment.
    p_changed_since timestamptz default null,
    -- 'added' for Entries never changed since they were added, 'changed' for those that have been.
    p_change text default null,
    -- A Rating range, either end optional. Set, it passes only Entries in Lists with Ratings on
    -- that hold a Rating inside it.
    p_rating_min numeric default null,
    p_rating_max numeric default null
)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(
        jsonb_agg(
            jsonb_build_object(
                'list_id', e.list_id,
                'entry', entry_json(e)
                    || jsonb_build_object('added_at', e.created_at)
                    -- A Rating kept from before the List switched Ratings off stays hidden, as the
                    -- List's own screen hides it, so it neither shows nor sorts.
                    || case when l.rating_enabled then '{}'::jsonb else jsonb_build_object('rating', null) end
            )
            order by e.updated_at desc, e.id
        ),
        '[]'::jsonb
    )
    from entry e
    join list l on l.id = e.list_id
    where e.id in (
        select recent.id
        from entry recent
        join list l on l.id = recent.list_id
        where l.account_id = auth.uid()
            and recent.deleted_at is null
            and (p_list_ids is null or recent.list_id = any (p_list_ids))
            and (not p_favorites_only or recent.favorite)
            and (p_changed_since is null or recent.updated_at >= p_changed_since)
            and (
                p_change is null
                or (p_change = 'added' and recent.updated_at = recent.created_at)
                or (p_change = 'changed' and recent.updated_at > recent.created_at)
            )
            and (
                (p_rating_min is null and p_rating_max is null)
                or (
                    l.rating_enabled
                    and recent.rating is not null
                    and (p_rating_min is null or recent.rating >= p_rating_min)
                    and (p_rating_max is null or recent.rating <= p_rating_max)
                )
            )
        order by recent.updated_at desc, recent.id
        limit p_limit
    );
$$;
