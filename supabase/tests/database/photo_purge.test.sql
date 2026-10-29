-- SQL-level test suite for #102: the `photo_purge` bookkeeping that makes a Photo purge retry until
-- Storage confirms its object is gone, and `sweep_photo_purges`, which reads pg_net's outcomes and
-- resends what failed. pg_net only answers after commit, so its answers here are written by hand
-- into `net._http_response`, keyed by the request ids the purges recorded. Run with
-- `supabase test db`. Fixtures are self-contained, except for the purge's Vault secrets, which only
-- seed.sql can supply.
begin;
create extension if not exists pgtap;

select plan(22);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '77777777-7777-7777-7777-777777777701', 'authenticated', 'authenticated', 'owner@purge.test');

insert into list (name, id, account_id, icon)
values (
    'List', '77777777-7777-7777-7777-777777777710', '77777777-7777-7777-7777-777777777701',
    '{"kind":"photo","photo_id":"77777777-7777-7777-7777-7777777777b0"}'
);
-- One Entry per Photo, each Photo its Entry's Main Photo. a0..a7 are removed below, one per
-- outcome the sweep has to handle. a8 stays live. c0 is for the reconciling tests.
insert into entry (id, list_id, name)
select ('77777777-7777-7777-7777-77777777773' || n)::uuid, '77777777-7777-7777-7777-777777777710', 'Entry ' || n
from generate_series(0, 9) n;

insert into photo (id, entry_id)
select ('77777777-7777-7777-7777-7777777777a' || n)::uuid, ('77777777-7777-7777-7777-77777777773' || n)::uuid
from generate_series(0, 8) n;

create function pg_temp.purge(p_photo_id uuid) returns photo_purge
language sql as $$ select * from photo_purge where photo_id = p_photo_id $$;

create function pg_temp.answer(p_photo_id uuid, p_status integer, p_content text, p_error text default null)
returns void
language sql as $$
    insert into net._http_response (id, status_code, content, error_msg, timed_out)
    values ((pg_temp.purge(p_photo_id)).request_id, p_status, p_content, p_error, p_error is not null);
$$;

create function pg_temp.deletes_sent_for(p_photo_id uuid) returns integer
language sql as $$
    select count(*)::integer from net.http_request_queue
    where method = 'DELETE' and url like '%/storage/v1/object/photo'
      and (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) = p_photo_id::text;
$$;

-- Recording

update photo set deleted_at = now()
where id between '77777777-7777-7777-7777-7777777777a0' and '77777777-7777-7777-7777-7777777777a7';

select is(
    (select count(*)::integer from photo_purge where photo_id between '77777777-7777-7777-7777-7777777777a0' and '77777777-7777-7777-7777-7777777777a8'),
    8,
    'each removed Photo records one purge, and a live one none'
);

select is(
    (select id from net.http_request_queue where id = (pg_temp.purge('77777777-7777-7777-7777-7777777777a0')).request_id),
    (select id from net.http_request_queue where method = 'DELETE' and (convert_from(body, 'UTF8')::jsonb -> 'prefixes' ->> 0) = '77777777-7777-7777-7777-7777777777a0'),
    'a purge records the id of the Storage delete it sent'
);

select ok(
    (select bool_and(attempts = 1 and done_at is null and sent_at is not null) from photo_purge
     where photo_id between '77777777-7777-7777-7777-7777777777a0' and '77777777-7777-7777-7777-7777777777a7'),
    'a fresh purge is one attempt, sent, and not yet done'
);

update list set icon = null where id = '77777777-7777-7777-7777-777777777710';

select isnt(
    (pg_temp.purge('77777777-7777-7777-7777-7777777777b0')).request_id,
    null,
    'a List icon removed records its purge too'
);

-- Sweeping
--   a0: Storage deleted it              a4: the request timed out
--   a1: Storage had nothing (400 + 404) a5: no answer yet, sent just now
--   a2: a plain 404                     a6: no answer, sent long ago (pg_net's record expired)
--   a3: Storage failed                  a7: done already

select pg_temp.answer('77777777-7777-7777-7777-7777777777a0', 200, '{"message":"Successfully deleted"}');
select pg_temp.answer('77777777-7777-7777-7777-7777777777a1', 400, '{"statusCode":"404","error":"not_found","message":"Object not found"}');
select pg_temp.answer('77777777-7777-7777-7777-7777777777a2', 404, '');
select pg_temp.answer('77777777-7777-7777-7777-7777777777a3', 500, '{"statusCode":"500","error":"internal"}');
select pg_temp.answer('77777777-7777-7777-7777-7777777777a4', null, null, 'Timeout of 5000 ms reached');
update photo_purge set sent_at = now() - interval '1 hour' where photo_id = '77777777-7777-7777-7777-7777777777a6';
update photo_purge set done_at = now() - interval '1 hour' where photo_id = '77777777-7777-7777-7777-7777777777a7';

create temp table before_sweep as select * from photo_purge;

select lives_ok($$ select sweep_photo_purges() $$, 'the sweep runs');

select isnt((pg_temp.purge('77777777-7777-7777-7777-7777777777a0')).done_at, null, 'a delete Storage confirmed is done');
select isnt((pg_temp.purge('77777777-7777-7777-7777-7777777777a1')).done_at, null, 'Storage''s "object not found" (a 400 carrying 404) is done');
select isnt((pg_temp.purge('77777777-7777-7777-7777-7777777777a2')).done_at, null, 'a plain 404 is done');

select is(
    (select row(p.done_at, p.attempts, p.request_id <> b.request_id)
     from photo_purge p join before_sweep b using (photo_id) where photo_id = '77777777-7777-7777-7777-7777777777a3'),
    row(null::timestamptz, 2, true),
    'a delete Storage failed is not done, and is sent again'
);
select is(pg_temp.deletes_sent_for('77777777-7777-7777-7777-7777777777a3'), 2, 'the retry is a second Storage delete for the same object');

select is((pg_temp.purge('77777777-7777-7777-7777-7777777777a4')).attempts, 2, 'a delete that timed out is sent again');

select is(
    (select row(p.attempts, p.request_id = b.request_id)
     from photo_purge p join before_sweep b using (photo_id) where photo_id = '77777777-7777-7777-7777-7777777777a5'),
    row(1, true),
    'a delete still in flight is left alone'
);

select is((pg_temp.purge('77777777-7777-7777-7777-7777777777a6')).attempts, 2, 'a delete whose answer never came is sent again');

select is(
    (select row(p.attempts, p.done_at = b.done_at)
     from photo_purge p join before_sweep b using (photo_id) where photo_id = '77777777-7777-7777-7777-7777777777a7'),
    row(1, true),
    'a purge already done is left alone'
);

-- Reconciling: bytes in the bucket that nothing live claims are purged, whether or not a purge
-- was ever recorded for them.

insert into photo (id, entry_id, deleted_at)
values ('77777777-7777-7777-7777-7777777777c0', '77777777-7777-7777-7777-777777777739', now());
insert into list (name, id, account_id, icon)
values (
    'List', '77777777-7777-7777-7777-777777777711', '77777777-7777-7777-7777-777777777701',
    '{"kind":"photo","photo_id":"77777777-7777-7777-7777-7777777777b1"}'
);
insert into storage.objects (bucket_id, name)
values
    ('photo', '77777777-7777-7777-7777-7777777777c0'), -- a removed Photo whose purge was never recorded
    ('photo', '77777777-7777-7777-7777-7777777777c1'), -- no row at all
    ('photo', '77777777-7777-7777-7777-7777777777a0'), -- confirmed deleted, yet here again
    ('photo', '77777777-7777-7777-7777-7777777777a8'), -- a live Photo
    ('photo', '77777777-7777-7777-7777-7777777777b1'); -- a live List icon

select sweep_photo_purges();

select is(
    (select row(attempts, done_at) from photo_purge where photo_id = '77777777-7777-7777-7777-7777777777c0'),
    row(1, null::timestamptz),
    'bytes of a removed Photo with no recorded purge are purged'
);
select is(pg_temp.deletes_sent_for('77777777-7777-7777-7777-7777777777c1'), 1, 'bytes no row claims are purged');
select is(
    (select row(attempts, done_at) from photo_purge where photo_id = '77777777-7777-7777-7777-7777777777a0'),
    row(2, null::timestamptz),
    'bytes still there after a purge was confirmed are purged again'
);
select is(pg_temp.deletes_sent_for('77777777-7777-7777-7777-7777777777a8'), 0, 'a live Photo''s bytes are kept');
select is(pg_temp.deletes_sent_for('77777777-7777-7777-7777-7777777777b1'), 0, 'a live List icon''s bytes are kept');

-- Who may touch it

set role authenticated;
set request.jwt.claims to '{"sub":"77777777-7777-7777-7777-777777777701","role":"authenticated"}';

select throws_ok($$ select * from photo_purge $$, '42501', null, 'a client cannot read the purges');
select throws_ok($$ select sweep_photo_purges() $$, '42501', null, 'a client cannot run the sweep');

reset role;

select is(
    (select schedule from cron.job where jobname = 'sweep-photo-purges'),
    '*/5 * * * *',
    'pg_cron runs the sweep every five minutes'
);

select * from finish();
rollback;
