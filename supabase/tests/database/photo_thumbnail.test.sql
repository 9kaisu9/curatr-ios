-- SQL-level test suite for a Photo's thumbnail: a small copy of its bytes stored beside them as
-- `<photo id>.thumb`, so a tile fetches tens of KB rather than the full Photo. The thumbnail is its
-- Photo's in every respect -- the same policies decide who may write and see it, and a purge
-- deletes it with the Photo (ADR-0006). Run with `supabase test db`. Fixtures are self-contained,
-- except for the purge's Vault secrets, which only seed.sql can supply.
begin;
create extension if not exists pgtap;

select plan(14);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '66666666-6666-6666-6666-666666666601', 'authenticated', 'authenticated', 'owner@thumb.test'),
    ('00000000-0000-0000-0000-000000000000', '66666666-6666-6666-6666-666666666602', 'authenticated', 'authenticated', 'other@thumb.test');

insert into list (name, id, account_id)
values ('List', '66666666-6666-6666-6666-666666666610', '66666666-6666-6666-6666-666666666601');

insert into entry (id, list_id, name)
values
    ('66666666-6666-6666-6666-666666666630', '66666666-6666-6666-6666-666666666610', 'Padella'),
    ('66666666-6666-6666-6666-666666666631', '66666666-6666-6666-6666-666666666610', 'Bao');

-- Each its Entry's Main Photo. a0 stays live; a1 is removed below, to see what its purge sends.
insert into photo (id, entry_id)
values
    ('66666666-6666-6666-6666-6666666666a0', '66666666-6666-6666-6666-666666666630'),
    ('66666666-6666-6666-6666-6666666666a1', '66666666-6666-6666-6666-666666666631');

-- Naming

select is(
    photo_id_for_object('66666666-6666-6666-6666-6666666666a0.thumb'),
    '66666666-6666-6666-6666-6666666666a0'::uuid,
    'a thumbnail''s object name refers to its Photo'
);

select is(
    photo_id_for_object('66666666-6666-6666-6666-6666666666a0'),
    '66666666-6666-6666-6666-6666666666a0'::uuid,
    'the Photo''s own object name still refers to it'
);

select is(
    photo_id_for_object('66666666-6666-6666-6666-6666666666a0.thumbs'),
    null,
    'a name that only starts like a thumbnail''s refers to nothing'
);

select is(
    photo_id_for_object('66666666-6666-6666-6666-6666666666a0.thumb.jpg'),
    null,
    'a thumbnail name with anything after it refers to nothing'
);

select is(
    photo_id_for_object('not-a-uuid.thumb'),
    null,
    'a thumbnail name without a Photo id refers to nothing'
);

-- Storage policies: the thumbnail's, exactly its Photo's.

set role authenticated;
set request.jwt.claims to '{"sub":"66666666-6666-6666-6666-666666666601","role":"authenticated"}';

select lives_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '66666666-6666-6666-6666-6666666666a0.thumb') $$,
    'the owner can upload a live Photo''s thumbnail'
);

select is(
    (select count(*)::integer from storage.objects where name = '66666666-6666-6666-6666-6666666666a0.thumb'),
    1,
    'the owner can see a live Photo''s thumbnail'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '66666666-6666-6666-6666-6666666666ff.thumb') $$,
    '42501',
    null,
    'a thumbnail cannot be uploaded for a Photo no row claims'
);

set request.jwt.claims to '{"sub":"66666666-6666-6666-6666-666666666602","role":"authenticated"}';

select is(
    (select count(*)::integer from storage.objects where name = '66666666-6666-6666-6666-6666666666a0.thumb'),
    0,
    'another Account cannot see the thumbnail'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '66666666-6666-6666-6666-6666666666a1.thumb') $$,
    '42501',
    null,
    'another Account cannot upload a thumbnail for the owner''s Photo'
);

reset role;

-- Purge: one Storage delete takes the Photo's bytes and its thumbnail together.

update photo set deleted_at = now() where id = '66666666-6666-6666-6666-6666666666a1';

select is(
    (select convert_from(body, 'UTF8')::jsonb -> 'prefixes'
     from net.http_request_queue where id = (select request_id from photo_purge where photo_id = '66666666-6666-6666-6666-6666666666a1')),
    '["66666666-6666-6666-6666-6666666666a1", "66666666-6666-6666-6666-6666666666a1.thumb"]'::jsonb,
    'removing a Photo sends one delete for its bytes and its thumbnail'
);

select ok(
    (select url like '%/storage/v1/object/photo' and headers ->> 'Content-Type' = 'application/json'
     from net.http_request_queue where id = (select request_id from photo_purge where photo_id = '66666666-6666-6666-6666-6666666666a1')),
    'the delete is the photo bucket''s bulk delete, with its names as JSON'
);

-- An orphaned thumbnail -- its Photo gone, its own bytes already purged -- is still found by the
-- sweep, because its name refers to the same Photo.

insert into storage.objects (bucket_id, name) values ('photo', '66666666-6666-6666-6666-6666666666a1.thumb');
update photo_purge set done_at = now() where photo_id = '66666666-6666-6666-6666-6666666666a1';

select lives_ok($$ select sweep_photo_purges() $$, 'the sweep runs');

select is(
    (select done_at from photo_purge where photo_id = '66666666-6666-6666-6666-6666666666a1'),
    null,
    'a thumbnail left behind after its Photo''s purge sends the purge again'
);

select * from finish();
rollback;
