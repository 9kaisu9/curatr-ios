-- SQL-level test suite for #105: a List icon photo held in the `photo` Storage bucket rather than
-- inline in `list.icon`. Covers the icon's shape, the Storage policies reaching it, the purge on
-- replace/remove/delete, the guard keeping an icon from claiming another object, the inline icons
-- the migration moved aside, and `public_photo_ids`. Run with `supabase test db`. Fixtures are
-- self-contained, except for the purge's Vault secrets, which only seed.sql can supply.
begin;
create extension if not exists pgtap;

select plan(27);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888801', 'authenticated', 'authenticated', 'owner@icon.test'),
    ('00000000-0000-0000-0000-000000000000', '88888888-8888-8888-8888-888888888802', 'authenticated', 'authenticated', 'other@icon.test');

-- The other Account's List, and an Entry Photo on it, for the guards below to collide with.
insert into list (name, id, account_id)
values ('List', '88888888-8888-8888-8888-888888888811', '88888888-8888-8888-8888-888888888802');
insert into entry (id, list_id, name)
values ('88888888-8888-8888-8888-888888888830', '88888888-8888-8888-8888-888888888811', 'Theirs');
insert into photo (id, entry_id)
values ('88888888-8888-8888-8888-8888888888e0', '88888888-8888-8888-8888-888888888830');

set role authenticated;
set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

-- Shape

select lives_ok(
    $$ select create_list(
        '88888888-8888-8888-8888-888888888810'::uuid, 'Coffee', '',
        '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888a0"}'::jsonb,
        'private', true, false, '[]'::jsonb
    ) $$,
    'create_list saves a List whose icon is a photo by reference'
);

select throws_ok(
    $$ update list set icon = '{"kind":"photo","jpeg_base64":"/9j/4AAQ"}'::jsonb
       where id = '88888888-8888-8888-8888-888888888810' $$,
    '23514',
    null,
    'a photo icon can no longer carry its bytes inline'
);

select throws_ok(
    $$ update list set icon = '{"kind":"photo","photo_id":"not-a-uuid"}'::jsonb
       where id = '88888888-8888-8888-8888-888888888810' $$,
    '23514',
    null,
    'a photo icon names its object by a uuid'
);

-- Storage policies

select lives_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '88888888-8888-8888-8888-8888888888a0') $$,
    'the owner can upload the bytes for their List''s icon'
);

select is(
    (select count(*)::integer from storage.objects where name = '88888888-8888-8888-8888-8888888888a0'),
    1,
    'the owner can see their List''s icon object'
);

select throws_ok(
    $$ insert into storage.objects (bucket_id, name) values ('photo', '88888888-8888-8888-8888-8888888888a9') $$,
    '42501',
    null,
    'bytes cannot be uploaded under a photo id no icon or Photo claims'
);

-- An icon can't claim an object something else already names: its purge would delete those bytes,
-- and the claim would read them.

select throws_ok(
    $$ update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888e0"}'::jsonb
       where id = '88888888-8888-8888-8888-888888888810' $$,
    'CT008',
    null,
    'an icon cannot name an Entry Photo''s object'
);

-- Bytes a failed purge left behind: nothing claims them, and nothing may claim them afresh -- an
-- honest claim always comes before its bytes, so the claim would only ever be reading someone
-- else's.
reset role;
insert into storage.objects (bucket_id, name) values ('photo', '88888888-8888-8888-8888-8888888888f0');
set role authenticated;

select throws_ok(
    $$ update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888f0"}'::jsonb
       where id = '88888888-8888-8888-8888-888888888810' $$,
    'CT008',
    null,
    'an icon cannot name bytes already in Storage'
);

select throws_ok(
    $$ select save_entry(
        '88888888-8888-8888-8888-888888888832'::uuid, '88888888-8888-8888-8888-888888888810'::uuid,
        'Orphan', null, '[]'::jsonb,
        '[{"id":"88888888-8888-8888-8888-8888888888f0","field_id":null,"position":0}]'::jsonb
    ) $$,
    'CT008',
    null,
    'an Entry Photo cannot name bytes already in Storage'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888802","role":"authenticated"}';

select is(
    (select count(*)::integer from storage.objects where name = '88888888-8888-8888-8888-8888888888a0'),
    0,
    'another Account cannot see the icon object'
);

select throws_ok(
    $$ update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888a0"}'::jsonb
       where id = '88888888-8888-8888-8888-888888888811' $$,
    'CT008',
    null,
    'another Account''s List cannot name the same icon object'
);

select throws_ok(
    $$ select save_entry(
        '88888888-8888-8888-8888-888888888831'::uuid, '88888888-8888-8888-8888-888888888811'::uuid,
        'Sneaky', null, '[]'::jsonb,
        '[{"id":"88888888-8888-8888-8888-8888888888a0","field_id":null,"position":0}]'::jsonb
    ) $$,
    'CT008',
    null,
    'an Entry Photo cannot name a List icon''s object'
);

set request.jwt.claims to '{"sub":"88888888-8888-8888-8888-888888888801","role":"authenticated"}';

-- Purge (ADR-0006)

update list set name = 'Coffee Shops' where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select count(*)::integer from net.http_request_queue where method = 'DELETE'),
    0,
    'an edit that keeps the icon deletes nothing'
);

update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888a1"}'::jsonb
where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select array_agg((convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0)) from net.http_request_queue where method = 'DELETE'),
    array['88888888-8888-8888-8888-8888888888a0'],
    'replacing a photo icon queues a Storage delete of the old one'
);

select ok(
    (select bool_and(url like '%/storage/v1/object/photo') from net.http_request_queue where method = 'DELETE'),
    'the icon purge targets the photo bucket through the Storage API'
);

select is(
    (select count(*)::integer from storage.objects where name = '88888888-8888-8888-8888-8888888888a0'),
    0,
    'a replaced icon''s object is no longer visible, even to its owner'
);

update list set icon = '{"kind":"symbol","name":"cup.and.saucer","icon_color":"black","background_color":"white"}'::jsonb
where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select count(*)::integer from net.http_request_queue
     where method = 'DELETE' and (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) = '88888888-8888-8888-8888-8888888888a1'),
    1,
    'swapping a photo icon for a symbol deletes the photo'
);

update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888a2"}'::jsonb
where id = '88888888-8888-8888-8888-888888888810';
update list set icon = null where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select count(*)::integer from net.http_request_queue
     where method = 'DELETE' and (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) = '88888888-8888-8888-8888-8888888888a2'),
    1,
    'removing a photo icon deletes the photo'
);

select is(
    (select count(*)::integer from net.http_request_queue where method = 'DELETE'),
    3,
    'a symbol icon, or none, deletes nothing of its own'
);

update list set icon = '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888a3"}'::jsonb
where id = '88888888-8888-8888-8888-888888888810';

-- public_photo_ids

reset role;

select is(
    (select count(*)::integer from public_photo_ids(array['88888888-8888-8888-8888-8888888888a3']::uuid[])),
    0,
    'a Private List''s icon is not public'
);

update list set visibility = 'public' where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select array_agg(ids) from public_photo_ids(array['88888888-8888-8888-8888-8888888888a3']::uuid[]) as ids),
    array['88888888-8888-8888-8888-8888888888a3']::uuid[],
    'a Public List''s icon is public'
);

-- A List deleted outright (Account Deletion's path) purges its icon too.
delete from list where id = '88888888-8888-8888-8888-888888888810';

select is(
    (select count(*)::integer from net.http_request_queue
     where method = 'DELETE' and (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) = '88888888-8888-8888-8888-8888888888a3'),
    1,
    'deleting a List deletes its icon photo'
);

-- The inline icons the migration moved aside, awaiting `upload-migrated-list-icons`

insert into list (name, id, account_id, icon)
values (
    'List', '88888888-8888-8888-8888-888888888812', '88888888-8888-8888-8888-888888888801',
    '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888b0"}'::jsonb
);
insert into list_icon_pending_upload (photo_id, list_id, jpeg_base64)
values ('88888888-8888-8888-8888-8888888888b0', '88888888-8888-8888-8888-888888888812', '/9j/4AAQ');

select ok(
    exists (select 1 from list_icon_pending_upload where photo_id = '88888888-8888-8888-8888-8888888888b0'),
    'an icon awaiting upload keeps its bytes aside'
);

update list set icon = null where id = '88888888-8888-8888-8888-888888888812';

select ok(
    not exists (select 1 from list_icon_pending_upload where photo_id = '88888888-8888-8888-8888-8888888888b0'),
    'removing an icon awaiting upload drops its bytes too, so they are never uploaded'
);

set role authenticated;

select throws_ok(
    $$ select * from list_icon_pending_upload $$,
    '42501',
    null,
    'no client can read the bytes awaiting upload'
);

reset role;

-- Without the Vault secrets, an icon removal refuses rather than leaving bytes behind.
insert into list (name, id, account_id, icon)
values (
    'List', '88888888-8888-8888-8888-888888888813', '88888888-8888-8888-8888-888888888801',
    '{"kind":"photo","photo_id":"88888888-8888-8888-8888-8888888888c0"}'::jsonb
);
delete from vault.secrets where name = 'service_role_key';

select throws_ok(
    $$ update list set icon = null where id = '88888888-8888-8888-8888-888888888813' $$,
    'CT007',
    null,
    'without its Vault secrets, the icon purge refuses'
);

select lives_ok(
    $$ update list set name = 'Still editable' where id = '88888888-8888-8888-8888-888888888813' $$,
    'an edit that keeps the icon needs no Vault secrets'
);

select * from finish();
rollback;
