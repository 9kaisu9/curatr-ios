-- Home's Recent Entries: the signed-in Account's most recently changed Entries across every List it
-- owns. Same shape per Entry as `load_entries`, so the client reads both through one decoder --
-- which is why the per-Entry JSON moves into `entry_json` here and `load_entries` is redefined over
-- it, rather than the two functions each spelling it out and drifting apart.

-- One Entry as `load_entries` has always returned it: its values for the List's live Fields, each
-- labelled with the Field's *current* Type (see `load_entries`' original comment in
-- 20261002120000_entry_edit_rpcs.sql for why). Security invoker and stable, like its callers, so
-- RLS on `field_value` and `field` applies to what it reads.
create or replace function entry_json(p_entry entry)
returns jsonb
language sql
stable
set search_path = public
as $$
    select jsonb_build_object(
        'id', p_entry.id,
        'name', p_entry.name,
        'rating', p_entry.rating,
        'values', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'field_id', fv.field_id,
                    'type', f.type,
                    'field_option_id', fv.field_option_id,
                    'text_value', fv.text_value,
                    'number_value', fv.number_value,
                    'date_value', fv.date_value,
                    'boolean_value', fv.boolean_value
                )
                order by f.position, fo.position, fv.created_at
            )
            from field_value fv
            join field f on f.id = fv.field_id and f.deleted_at is null
            left join field_option fo on fo.id = fv.field_option_id
            where fv.entry_id = p_entry.id
        ), '[]'::jsonb)
    );
$$;

create or replace function load_entries(p_list_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(jsonb_agg(entry_json(e) order by e.created_at desc, e.id), '[]'::jsonb)
    from entry e
    where e.list_id = p_list_id and e.deleted_at is null;
$$;

-- "Recent" is the last change, not creation: editing an old Entry is activity too, and `updated_at`
-- is set at creation and bumped by `update_entry`, so it covers both.
--
-- Owned Lists only, filtered on `account_id` explicitly rather than left to RLS -- the same choice
-- `loadOwnedLists` makes, for the same reason: once Sharing (#87/#88) lets an Account see Lists it
-- doesn't own, RLS alone would quietly turn "my recent Entries" into everyone's it can see.
create or replace function load_recent_entries(p_limit integer)
returns jsonb
language sql
stable
set search_path = public
as $$
    select coalesce(
        jsonb_agg(jsonb_build_object('list_id', e.list_id, 'entry', entry_json(e))
            order by e.updated_at desc, e.id),
        '[]'::jsonb
    )
    from entry e
    where e.id in (
        select recent.id
        from entry recent
        join list l on l.id = recent.list_id
        where l.account_id = auth.uid() and recent.deleted_at is null
        order by recent.updated_at desc, recent.id
        limit p_limit
    );
$$;
