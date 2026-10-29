-- SQL-level test suite for #86's Photo: the `photo` table and its limits, the Entry RPCs carrying
-- Photos, the Storage policies tying an object to its row, the purge trigger, and which Photos
-- the Share Link page may sign. Run with `supabase test db`. Fixtures are self-contained,
-- independent of supabase/seed.sql -- except for the purge's two Vault secrets, which only seed.sql
-- can supply.
begin;
create extension if not exists pgtap;

select plan(39);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@photo.test'),
    ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999902', 'authenticated', 'authenticated', 'other@photo.test');

insert into list (name, id, account_id)
values
    ('List', '99999999-9999-9999-9999-999999999910', '99999999-9999-9999-9999-999999999901'),
    ('List', '99999999-9999-9999-9999-999999999911', '99999999-9999-9999-9999-999999999902');

-- Snaps (photo) and Notes (text) on the owner's List, Theirs (photo) on the other Account's.
insert into field (id, list_id, type, position)
values
    ('99999999-9999-9999-9999-999999999920', '99999999-9999-9999-9999-999999999910', 'photo', 0),
    ('99999999-9999-9999-9999-999999999921', '99999999-9999-9999-9999-999999999910', 'text', 1),
    ('99999999-9999-9999-9999-999999999922', '99999999-9999-9999-9999-999999999911', 'photo', 0);

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

-- save_entry

select lives_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999930'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'Padella', null, '[]'::jsonb,
        '[{"id":"99999999-9999-9999-9999-9999999999a0","field_id":null,"position":0},
          {"id":"99999999-9999-9999-9999-9999999999a1","field_id":"99999999-9999-9999-9999-999999999920","position":1},
          {"id":"99999999-9999-9999-9999-9999999999a2","field_id":"99999999-9999-9999-9999-999999999920","position":0},
          {"id":"99999999-9999-9999-9999-9999999999a3","field_id":"99999999-9999-9999-9999-999999999921","position":0},
          {"id":"99999999-9999-9999-9999-9999999999a4","field_id":"99999999-9999-9999-9999-999999999922","position":0}]'::jsonb
    ) $$,
    'save_entry saves an Entry with Photos'
);

select is(
    (select array_agg(id order by id) from photo where entry_id = '99999999-9999-9999-9999-999999999930'),
    array[
        '99999999-9999-9999-9999-9999999999a0',
        '99999999-9999-9999-9999-9999999999a1',
        '99999999-9999-9999-9999-9999999999a2'
    ]::uuid[],
    'save_entry writes the Main Photo and Photo Field rows, and drops Photos for a non-Photo or foreign Field'
);

select lives_ok(
    $$ select save_entry(
        '99999999-9999-9999-9999-999999999931'::uuid,
        '99999999-9999-9999-9999-999999999910'::uuid,
        'No Photos', null, '[]'::jsonb
    ) $$,
    'save_entry still accepts a call that says nothing about Photos'
);

-- load_entries

select is(
    (select e -> 'photos' from jsonb_array_elements(
        load_entries('99999999-9999-9999-9999-999999999910'::uuid)) as e where e ->> 'name' = 'Padella'),
    '[{"id":"99999999-9999-9999-9999-9999999999a0","field_id":null,"position":0},
      {"id":"99999999-9999-9999-9999-9999999999a2","field_id":"99999999-9999-9999-9999-999999999920","position":0},
      {"id":"99999999-9999-9999-9999-9999999999a1","field_id":"99999999-9999-9999-9999-999999999920","position":1}]'::jsonb,
    'load_entries carries the Main Photo first, then each Field''s Photos in order'
);

select is(
    (select e -> 'photos' from jsonb_array_elements(
        load_entries('99999999-9999-9999-9999-999999999910'::uuid)) as e where e ->> 'name' = 'No Photos'),
    '[]'::jsonb,
    'load_entries carries an empty list for an Entry with no Photos'
);

-- Limits

select throws_ok(
    $$ insert into photo (id, entry_id, field_id)
       values ('99999999-9999-9999-9999-9999999999b0', '99999999-9999-9999-9999-999999999930', null) $$,
    'CT006',
    null,
    'an Entry holds at most one Main Photo'
);

insert into photo (id, entry_id, field_id, position)
select gen_random_uuid(), '99999999-9999-9999-9999-999999999931', '99999999-9999-9999-9999-999999999920', n
from generate_series(0, 9) as n;

select is(
    (select count(*)::integer from photo where entry_id = '99999999-9999-9999-9999-999999999931'),
    10,
    'a Photo Field holds ten Photos'
);

select throws_ok(
    $$ insert into photo (id, entry_id, field_id)
       values ('99999999-9999-9999-9999-9999999999b1', '99999999-9999-9999-9999-999999999931',
               '99999999-9999-9999-9999-999999999920') $$,
    'CT006',
    null,
    'a Photo Field holds no more than ten Photos'
);

-- update_entry

select lives_ok(
    $$ select update_entry(
        '99999999-9999-9999-9999-999999999930'::uuid, 'Padella', null,
        array['99999999-9999-9999-9999-999999999920']::uuid[], '[]'::jsonb,
        '[{"id":"99999999-9999-9999-9999-9999999999a0","field_id":null,"position":0},
          {"id":"99999999-9999-9999-9999-9999999999a1","field_id":"99999999-9999-9999-9999-999999999920","position":0},
          {"id":"99999999-9999-9999-9999-9999999999a5","field_id":"99999999-9999-9999-9999-999999999920","position":1}]'::jsonb
    ) $$,
    'update_entry saves an edit that removes one Photo, reorders one and adds one'
);

select ok(
    (select deleted_at is not null from photo where id = '99999999-9999-9999-9999-9999999999a2'),
    'a Photo the edit no longer names is soft-deleted'
);

select is(
    (select position from photo where id = '99999999-9999-9999-9999-9999999999a1'),
    0,
    'a kept Photo takes its new position'
);

select ok(
    exists (select 1 from photo where id = '99999999-9999-9999-9999-9999999999a5' and deleted_at is null),
    'a Photo the edit adds is written'
);

select lives_ok(
    $$ select update_entry(
        '99999999-9999-9999-9999-999999999930'::uuid, 'Padella', null,
        array[]::uuid[], '[]'::jsonb,
        '[]'::jsonb
    ) $$,
    'update_entry saves an edit covering no Photo Field that drops the Main Photo'
);

select is(
    (select array_agg(id order by id) from photo
     where entry_id = '99999999-9999-9999-9999-999999999930' and deleted_at is null),
    array['99999999-9999-9999-9999-9999999999a1', '99999999-9999-9999-9999-9999999999a5']::uuid[],
    'Main Photo is always covered, and an uncovered Field keeps its Photos'
);

select lives_ok(
    $$ select update_entry(
        '99999999-9999-9999-9999-999999999931'::uuid, 'No Photos', null,
        array['99999999-9999-9999-9999-999999999920']::uuid[], '[]'::jsonb
    ) $$,
    'update_entry still accepts a call that says nothing about Photos'
);

select is(
    (select count(*)::integer from photo
     where entry_id = '99999999-9999-9999-9999-999999999931' and deleted_at is null),
    10,
    'an edit that says nothing about Photos leaves them all in place'
);

-- Purge (ADR-0006): each Photo that left queued exactly one Storage API delete for its object.

select is(
    (select array_agg((convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) order by (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0))
     from net.http_request_queue where method = 'DELETE'),
    array['99999999-9999-9999-9999-9999999999a0', '99999999-9999-9999-9999-9999999999a2'],
    'removing a Photo queues a Storage delete of its object, and nothing else does'
);

select ok(
    (select bool_and(url like '%/storage/v1/object/photo') from net.http_request_queue where method = 'DELETE'),
    'the purge targets the photo bucket through the Storage API'
);

-- Storage policies

select lives_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '99999999-9999-9999-9999-9999999999a1') $$,
    'the owner can upload the bytes for a live Photo'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '99999999-9999-9999-9999-9999999999ff') $$,
    '42501',
    null,
    'bytes cannot be uploaded under a name no Photo row claims'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', 'not-a-uuid') $$,
    '42501',
    null,
    'bytes cannot be uploaded under a name that is not a Photo id'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '99999999-9999-9999-9999-9999999999a2') $$,
    '42501',
    null,
    'bytes cannot be uploaded for a removed Photo'
);

select is(
    (select count(*)::integer from storage.objects where name = '99999999-9999-9999-9999-9999999999a1'),
    1,
    'the owner can see a live Photo''s object'
);

set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999902","role":"authenticated"}';

select is(
    (select count(*)::integer from storage.objects where name = '99999999-9999-9999-9999-9999999999a1'),
    0,
    'another Account cannot see the object'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '99999999-9999-9999-9999-9999999999a5') $$,
    '42501',
    null,
    'another Account cannot upload bytes for the owner''s Photo'
);

select is(
    (select count(*)::integer from photo where entry_id = '99999999-9999-9999-9999-999999999930'),
    0,
    'another Account cannot see the owner''s Photo rows'
);

set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

-- Schema: Photos count as a Photo Field's values

select is(
    (select f -> 'has_values' from jsonb_array_elements(
        load_schema('99999999-9999-9999-9999-999999999910'::uuid) -> 'fields') as f
     where f ->> 'id' = '99999999-9999-9999-9999-999999999920'),
    'true'::jsonb,
    'a Photo Field holding Photos has values'
);

select is(
    (select f -> 'missing_count' from jsonb_array_elements(
        load_schema('99999999-9999-9999-9999-999999999910'::uuid) -> 'fields') as f
     where f ->> 'id' = '99999999-9999-9999-9999-999999999920'),
    '0'::jsonb,
    'an Entry holding Photos is not missing a value for that Field'
);

select lives_ok(
    $$ select save_schema(
        '99999999-9999-9999-9999-999999999910'::uuid, true, false,
        '[{"id":"99999999-9999-9999-9999-999999999920","name":"Snaps","type":"text","is_required":false,"position":0,"lower_bound":null,"upper_bound":null,"options":[]},
          {"id":"99999999-9999-9999-9999-999999999921","name":"Notes","type":"text","is_required":false,"position":1,"lower_bound":null,"upper_bound":null,"options":[]}]'::jsonb
    ) $$,
    'save_schema accepts a draft changing a Photo Field''s Type'
);

select is(
    (select type::text from field where id = '99999999-9999-9999-9999-999999999920'),
    'photo',
    'a Photo Field holding Photos keeps its Type'
);

-- delete_entry

select lives_ok(
    $$ select delete_entry('99999999-9999-9999-9999-999999999930'::uuid) $$,
    'delete_entry deletes an Entry with Photos'
);

select is(
    (select count(*)::integer from photo
     where entry_id = '99999999-9999-9999-9999-999999999930' and deleted_at is null),
    0,
    'deleting an Entry soft-deletes every Photo in it'
);

select is(
    (select count(*)::integer from net.http_request_queue where method = 'DELETE'),
    4,
    'deleting an Entry queues a Storage delete for each of its Photos'
);

select is(
    (select count(*)::integer from storage.objects where name = '99999999-9999-9999-9999-9999999999a1'),
    0,
    'a deleted Entry''s Photo is no longer visible, even to its owner'
);

-- public_photo_ids

select throws_ok(
    $$ select public_photo_ids(array['99999999-9999-9999-9999-9999999999a1']::uuid[]) $$,
    '42501',
    null,
    'an authenticated client cannot ask which Photos are public'
);

reset role;

select is(
    (select count(*)::integer from public_photo_ids(
        (select array_agg(id) from photo where entry_id = '99999999-9999-9999-9999-999999999931'))),
    0,
    'no Photo in a Private List is public'
);

update list set visibility = 'public' where id = '99999999-9999-9999-9999-999999999910';

select is(
    (select count(*)::integer from share_link_photo_ids(
        (select token from share_link where list_id = '99999999-9999-9999-9999-999999999910'),
        (select array_agg(id) from photo where entry_id = '99999999-9999-9999-9999-999999999931'))),
    10,
    'a live Entry''s Photos in a Public List are signed for its Share Link (share_link_photo_ids.test.sql has the rest)'
);

-- A List deleted outright (Account Deletion's path) cascades its Photo rows away; each live one
-- still has its bytes purged.
delete from list where id = '99999999-9999-9999-9999-999999999910';

select is(
    (select count(*)::integer from net.http_request_queue where method = 'DELETE'),
    14,
    'a List deleted outright purges every live Photo it held, and no already-removed one twice'
);

insert into list (name, id, account_id)
values ('List', '99999999-9999-9999-9999-999999999912', '99999999-9999-9999-9999-999999999901');
insert into entry (id, list_id, name)
values ('99999999-9999-9999-9999-999999999932', '99999999-9999-9999-9999-999999999912', 'Unpurgeable');
insert into photo (id, entry_id)
values ('99999999-9999-9999-9999-9999999999c0', '99999999-9999-9999-9999-999999999932');

delete from vault.secrets where name = 'service_role_key';

select throws_ok(
    $$ update photo set deleted_at = now() where id = '99999999-9999-9999-9999-9999999999c0' $$,
    'CT007',
    null,
    'without its Vault secrets, the purge refuses rather than leaving bytes behind'
);

select * from finish();
rollback;
