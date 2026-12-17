-- SQL-level test suite for load_recent_entries' filters (#300): each narrows the Account's Entries
-- before the limit applies. Run with `supabase test db`. Fixtures are self-contained.
begin;
create extension if not exists pgtap;

select plan(12);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '30030030-0300-3003-0030-030030030001', 'authenticated', 'authenticated', 'recent-filters@test.local');

insert into list (name, id, account_id, rating_enabled)
values
    ('Wines', '30030030-0300-3003-0030-030030030010', '30030030-0300-3003-0030-030030030001', true),
    ('Hikes', '30030030-0300-3003-0030-030030030011', '30030030-0300-3003-0030-030030030001', true),
    ('No Ratings', '30030030-0300-3003-0030-030030030012', '30030030-0300-3003-0030-030030030001', false);

-- Most recently changed first: Hike today (edited), Wine A an hour ago (added), Unrated two days ago
-- (added, keeps a Rating from before Ratings were switched off), Wine B ten days ago (edited, Favorite).
insert into entry (id, list_id, name, rating, favorite, created_at, updated_at)
values
    ('30030030-0300-3003-0030-030030030030', '30030030-0300-3003-0030-030030030011', 'Hike', 4.0, false, now() - interval '5 days', now()),
    ('30030030-0300-3003-0030-030030030031', '30030030-0300-3003-0030-030030030010', 'Wine A', 8.5, false, now() - interval '1 hour', now() - interval '1 hour'),
    ('30030030-0300-3003-0030-030030030032', '30030030-0300-3003-0030-030030030012', 'Unrated', 9.0, false, now() - interval '2 days', now() - interval '2 days'),
    ('30030030-0300-3003-0030-030030030033', '30030030-0300-3003-0030-030030030010', 'Wine B', 6.0, true, now() - interval '20 days', now() - interval '10 days');

set role authenticated;
set request.jwt.claims to '{"sub":"30030030-0300-3003-0030-030030030001","role":"authenticated"}';

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(load_recent_entries(10)) as r),
    '["Hike", "Wine A", "Unrated", "Wine B"]'::jsonb,
    'with only a limit, every live Entry, most recently changed first'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(1, p_list_ids => array['30030030-0300-3003-0030-030030030010']::uuid[])) as r),
    '["Wine A"]'::jsonb,
    'a Lists filter narrows before the limit: Wines'' most recent, not the Account''s'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_list_ids => array['30030030-0300-3003-0030-030030030010', '30030030-0300-3003-0030-030030030011']::uuid[])) as r),
    '["Hike", "Wine A", "Wine B"]'::jsonb,
    'a Lists filter passes an Entry in any of its Lists'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(1, p_favorites_only => true)) as r),
    '["Wine B"]'::jsonb,
    'Favorites only narrows before the limit'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_changed_since => now() - interval '7 days')) as r),
    '["Hike", "Wine A", "Unrated"]'::jsonb,
    'a When filter passes only Entries added or changed since then'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_change => 'added')) as r),
    '["Wine A", "Unrated"]'::jsonb,
    'added passes only Entries never changed since they were added'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_change => 'changed')) as r),
    '["Hike", "Wine B"]'::jsonb,
    'changed passes only Entries changed since they were added'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_rating_min => 5)) as r),
    '["Wine A", "Wine B"]'::jsonb,
    'a Rating range passes only Ratings inside it, never one in a List with Ratings off'
);

select is(
    (select jsonb_agg(r -> 'entry' ->> 'name') from jsonb_array_elements(
        load_recent_entries(10, p_rating_min => 5, p_rating_max => 7, p_list_ids => array['30030030-0300-3003-0030-030030030010']::uuid[])) as r),
    '["Wine B"]'::jsonb,
    'filters combine, every one holding'
);

select is(
    (select r -> 'entry' ->> 'added_at' is not null from jsonb_array_elements(load_recent_entries(1)) as r),
    true,
    'a recent Entry carries when it was added'
);

select is(
    jsonb_array_length(load_recent_entries(10, p_change => 'sideways')),
    0,
    'an unknown change passes nothing'
);

select is(
    (select r -> 'entry' -> 'rating' from jsonb_array_elements(load_recent_entries(10)) as r
     where r -> 'entry' ->> 'name' = 'Unrated'),
    'null'::jsonb,
    'an Entry in a List with Ratings off carries no Rating'
);

select * from finish();
rollback;
