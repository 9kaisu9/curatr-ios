-- SQL-level test suite for #103: deleting a Photo Field deletes its Photos, so their bytes are
-- purged as removing each Photo would (ADR-0006), and the orphan sweep counts a Photo in a deleted
-- Field or Entry as claiming nothing. Run with `supabase test db`. Fixtures are self-contained,
-- except for the purge's Vault secrets, which only seed.sql can supply.
begin;
create extension if not exists pgtap;

select plan(12);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '10310310-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'owner@photo-field.test');

insert into list (name, id, account_id)
values ('List', '10310310-0000-0000-0000-000000000010', '10310310-0000-0000-0000-000000000001');

-- f0: Menu (Photo), deleted below. f1: Dishes (Photo), kept. f2: Notes (Text), deleted first.
insert into field (id, list_id, type, name, position)
values
    ('10310310-0000-0000-0000-0000000000f0', '10310310-0000-0000-0000-000000000010', 'photo', 'Menu', 0),
    ('10310310-0000-0000-0000-0000000000f1', '10310310-0000-0000-0000-000000000010', 'photo', 'Dishes', 1),
    ('10310310-0000-0000-0000-0000000000f2', '10310310-0000-0000-0000-000000000010', 'text', 'Notes', 2);

insert into entry (id, list_id, name)
values
    ('10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-000000000010', 'Padella'),
    ('10310310-0000-0000-0000-000000000031', '10310310-0000-0000-0000-000000000010', 'Bao');

--   a0, a1: Menu, live          b0: Dishes, live
--   a2: Menu, already removed   c0: Padella's Main Photo
--   a3: Menu, on another Entry
insert into photo (id, entry_id, field_id, position, deleted_at)
values
    ('10310310-0000-0000-0000-0000000000a0', '10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-0000000000f0', 0, null),
    ('10310310-0000-0000-0000-0000000000a1', '10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-0000000000f0', 1, null),
    ('10310310-0000-0000-0000-0000000000a2', '10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-0000000000f0', 2, '2026-10-01'),
    ('10310310-0000-0000-0000-0000000000a3', '10310310-0000-0000-0000-000000000031', '10310310-0000-0000-0000-0000000000f0', 0, null),
    ('10310310-0000-0000-0000-0000000000b0', '10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-0000000000f1', 0, null),
    ('10310310-0000-0000-0000-0000000000c0', '10310310-0000-0000-0000-000000000030', null, 0, null);

create function pg_temp.field_json(p_id text, p_name text, p_type text, p_position integer)
returns jsonb
language sql as $$
    select jsonb_build_object(
        'id', p_id, 'name', p_name, 'type', p_type, 'is_required', false, 'position', p_position,
        'lower_bound', null, 'upper_bound', null, 'options', '[]'::jsonb
    );
$$;

create function pg_temp.live_photos() returns text
language sql as $$
    select string_agg(right(id::text, 2), ',' order by id) from photo where deleted_at is null;
$$;

set role authenticated;
set request.jwt.claims to '{"sub":"10310310-0000-0000-0000-000000000001","role":"authenticated"}';

-- A Text Field deleted

select save_schema(
    '10310310-0000-0000-0000-000000000010', false, false,
    jsonb_build_array(
        pg_temp.field_json('10310310-0000-0000-0000-0000000000f0', 'Menu', 'photo', 0),
        pg_temp.field_json('10310310-0000-0000-0000-0000000000f1', 'Dishes', 'photo', 1)
    )
);

reset role;

select is(pg_temp.live_photos(), 'a0,a1,a3,b0,c0', 'deleting a Field of another Type leaves every Photo alone');
select is((select count(*)::integer from photo_purge where photo_id::text like '10310310-%'), 0, '...and purges nothing');

-- A Photo Field deleted

set role authenticated;

select lives_ok(
    $$ select save_schema(
        '10310310-0000-0000-0000-000000000010', false, false,
        jsonb_build_array(pg_temp.field_json('10310310-0000-0000-0000-0000000000f1', 'Dishes', 'photo', 0))
    ) $$,
    'the owner deletes a Photo Field'
);

reset role;

select is(pg_temp.live_photos(), 'b0,c0', 'every Photo in the deleted Field is deleted with it, on every Entry');
select is(
    (select string_agg(right(photo_id::text, 2), ',' order by photo_id) from photo_purge where photo_id::text like '10310310-%'),
    'a0,a1,a3',
    '...and each one''s bytes are purged'
);
select is(
    (select deleted_at from photo where id = '10310310-0000-0000-0000-0000000000a2'),
    '2026-10-01'::timestamptz,
    'a Photo removed before its Field keeps when it was removed, and is not purged again'
);
select is(
    (select deleted_at from photo where id = '10310310-0000-0000-0000-0000000000a0'),
    (select deleted_at from field where id = '10310310-0000-0000-0000-0000000000f0'),
    'the Photos go in the same moment as their Field'
);

-- The sweep: bytes whose Photo row is live but whose Field or Entry is deleted claim nothing, so
-- the bound holds even if some path deletes one without its Photos.

insert into field (id, list_id, type, name, position, deleted_at)
values ('10310310-0000-0000-0000-0000000000f3', '10310310-0000-0000-0000-000000000010', 'photo', 'Old', 3, now());
insert into entry (id, list_id, name, deleted_at)
values ('10310310-0000-0000-0000-000000000032', '10310310-0000-0000-0000-000000000010', 'Gone', now());
insert into photo (id, entry_id, field_id)
values
    ('10310310-0000-0000-0000-0000000000d0', '10310310-0000-0000-0000-000000000030', '10310310-0000-0000-0000-0000000000f3'),
    ('10310310-0000-0000-0000-0000000000d1', '10310310-0000-0000-0000-000000000032', null);
insert into storage.objects (bucket_id, name)
values
    ('photo', '10310310-0000-0000-0000-0000000000d0'),
    ('photo', '10310310-0000-0000-0000-0000000000d1'),
    ('photo', '10310310-0000-0000-0000-0000000000b0'),
    ('photo', '10310310-0000-0000-0000-0000000000b0.thumb'),
    ('photo', '10310310-0000-0000-0000-0000000000c0');

select sweep_photo_purges();

select isnt(
    (select attempts from photo_purge where photo_id = '10310310-0000-0000-0000-0000000000d0'),
    null,
    'the sweep purges the bytes of a live Photo row in a deleted Field'
);
select isnt(
    (select attempts from photo_purge where photo_id = '10310310-0000-0000-0000-0000000000d1'),
    null,
    'the sweep purges the bytes of a live Photo row in a deleted Entry'
);
select is(
    (select count(*)::integer from photo_purge where photo_id = '10310310-0000-0000-0000-0000000000b0'),
    0,
    'the sweep keeps a Photo Field''s live Photo, thumbnail and all'
);
select is(
    (select count(*)::integer from photo_purge where photo_id = '10310310-0000-0000-0000-0000000000c0'),
    0,
    'the sweep keeps a live Main Photo'
);

select is(
    (select deleted_at from photo where id = '10310310-0000-0000-0000-0000000000b0'),
    null,
    'a Photo in a Field still in the Schema is untouched throughout'
);

select * from finish();
rollback;
