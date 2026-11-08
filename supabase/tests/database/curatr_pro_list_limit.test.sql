-- #249: the List limit (ADR-0014). An Account without Curatr Pro may own `app_config.list_limit`
-- Lists; with it, or in Apple's billing grace period, there is no List limit. Only creating a List
-- is ever stopped, every route that inserts a `list` row is held to it, and only Lists the Account
-- owns count. Run with `supabase test db`. Fixtures are self-contained, independent of
-- supabase/seed.sql.
--
-- Accounts: 01 is free; 02 subscribes; 03 is in billing grace; 04 owns Lists 01 holds a grant on
-- and Watches.
begin;
create extension if not exists pgtap;

select plan(17);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '24924924-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'free@list-limit.test'),
    ('00000000-0000-0000-0000-000000000000', '24924924-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'pro@list-limit.test'),
    ('00000000-0000-0000-0000-000000000000', '24924924-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'grace@list-limit.test'),
    ('00000000-0000-0000-0000-000000000000', '24924924-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'other@list-limit.test');

select is((select list_limit from app_config), 5, 'an Account without Curatr Pro may own 5 Lists');

-- ---------------------------------------------------------------------------------------------
-- Lists held by grant or Watched don't count
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"24924924-0000-0000-0000-000000000004","role":"authenticated"}';
select create_list('24924924-0000-0000-0000-000000000401'::uuid, 'Granted', '', null, 'private', true, false, '[]'::jsonb);
select create_list('24924924-0000-0000-0000-000000000402'::uuid, 'Watched', '', null, 'public', true, false, '[]'::jsonb);

reset role;
insert into list_grant (list_id, account_id, permission)
values ('24924924-0000-0000-0000-000000000401', '24924924-0000-0000-0000-000000000001', 'edit');
insert into watch (account_id, list_id, list_name)
values ('24924924-0000-0000-0000-000000000001', '24924924-0000-0000-0000-000000000402', 'Watched');
set role authenticated;

set request.jwt.claims to '{"sub":"24924924-0000-0000-0000-000000000001","role":"authenticated"}';
select create_list('24924924-0000-0000-0000-000000000101'::uuid, 'One', '', null, 'private', true, false, '[]'::jsonb);
select create_list('24924924-0000-0000-0000-000000000102'::uuid, 'Two', '', null, 'public', true, false, '[]'::jsonb);
select create_list('24924924-0000-0000-0000-000000000103'::uuid, 'Three', '', null, 'private', true, false, '[]'::jsonb);
select create_list('24924924-0000-0000-0000-000000000104'::uuid, 'Four', '', null, 'private', true, false, '[]'::jsonb);

select results_eq(
    $$ select list_limit, owned from my_list_allowance() $$,
    $$ values (5, 4) $$,
    'the app reads the limit and how many Lists the Account owns, not counting one it holds a grant on or Watches'
);

select lives_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000105'::uuid, 'Five', '', null, 'private', true, false, '[]'::jsonb) $$,
    'a fifth List is allowed, whatever the Account Watches or holds a grant on'
);

-- ---------------------------------------------------------------------------------------------
-- A sixth List is refused without a subscription, on every route
-- ---------------------------------------------------------------------------------------------

select throws_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000106'::uuid, 'Six', '', null, 'private', true, false, '[]'::jsonb) $$,
    'CT022',
    'list_limit_reached',
    'a sixth List is refused without a subscription, with its own SQLSTATE'
);

select throws_ok(
    $$ insert into list (id, account_id, name) values
       ('24924924-0000-0000-0000-000000000107', '24924924-0000-0000-0000-000000000001', 'Sneaky') $$,
    'CT022',
    'list_limit_reached',
    'a List inserted directly, not through create_list, is held to the same limit'
);

select is(
    (select count(*)::int from list where account_id = '24924924-0000-0000-0000-000000000001'),
    5,
    'nothing of a refused List is left behind'
);

-- ---------------------------------------------------------------------------------------------
-- At or over the limit, the Account keeps using everything it owns
-- ---------------------------------------------------------------------------------------------

reset role;
update app_config set list_limit = 3;
set role authenticated;

select lives_ok(
    $$ select save_entry('24924924-0000-0000-0000-000000000110'::uuid, '24924924-0000-0000-0000-000000000105'::uuid,
                         'Still adding', null, '[]'::jsonb) $$,
    'an Account over the limit can still add Entries to its Lists'
);

select lives_ok(
    $$ update list set name = 'Renamed' where id = '24924924-0000-0000-0000-000000000101' $$,
    'an Account over the limit can still edit its Lists'
);

select is(
    (select name from list where id = '24924924-0000-0000-0000-000000000101'),
    'Renamed',
    'the edit landed'
);

select results_eq(
    $$ select list_limit, owned from my_list_allowance() $$,
    $$ values (3, 5) $$,
    'lowering the number in data lowers the limit with no app update, and deletes nothing'
);

-- ---------------------------------------------------------------------------------------------
-- Deleting a List frees its place; raising the number raises the limit
-- ---------------------------------------------------------------------------------------------

reset role;
update app_config set list_limit = 5;
set role authenticated;

select delete_list('24924924-0000-0000-0000-000000000105'::uuid);

select lives_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000108'::uuid, 'Replacement', '', null, 'private', true, false, '[]'::jsonb) $$,
    'deleting a List frees its place'
);

reset role;
update app_config set list_limit = 6;
set role authenticated;

select lives_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000109'::uuid, 'Six at last', '', null, 'private', true, false, '[]'::jsonb) $$,
    'raising the number in data raises the limit'
);

reset role;
update app_config set list_limit = 5;

-- ---------------------------------------------------------------------------------------------
-- Curatr Pro, or billing grace, has no List limit
-- ---------------------------------------------------------------------------------------------

select record_app_store_subscription(
    '24924924-0000-0000-0000-000000000002', 'otx-249-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '20 days', null, null, now()
);
select record_app_store_subscription(
    '24924924-0000-0000-0000-000000000003', 'otx-249-3', 'io.curatr.Curatr.subscription.annual', 'Xcode',
    now() - interval '1 day', now() + interval '5 days', null, now()
);

set role authenticated;
set request.jwt.claims to '{"sub":"24924924-0000-0000-0000-000000000002","role":"authenticated"}';
select create_list(('24924924-0000-0000-0000-00000000020' || n)::uuid, 'Pro ' || n, '', null, 'private', true, false, '[]'::jsonb)
from generate_series(1, 5) as n;

select lives_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000206'::uuid, 'Pro six', '', null, 'private', true, false, '[]'::jsonb) $$,
    'a sixth List is allowed with a subscription'
);

select results_eq(
    $$ select list_limit, owned from my_list_allowance() $$,
    $$ values (null::integer, 6) $$,
    'a subscriber reads no List limit'
);

set request.jwt.claims to '{"sub":"24924924-0000-0000-0000-000000000003","role":"authenticated"}';
select create_list(('24924924-0000-0000-0000-00000000030' || n)::uuid, 'Grace ' || n, '', null, 'private', true, false, '[]'::jsonb)
from generate_series(1, 5) as n;

select lives_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000306'::uuid, 'Grace six', '', null, 'private', true, false, '[]'::jsonb) $$,
    'a sixth List is allowed during billing grace'
);

-- ---------------------------------------------------------------------------------------------
-- Lapsing locks nothing
-- ---------------------------------------------------------------------------------------------

reset role;
select record_app_store_subscription(
    '24924924-0000-0000-0000-000000000002', 'otx-249-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() - interval '1 day', null, null, now() + interval '1 second'
);
set role authenticated;
set request.jwt.claims to '{"sub":"24924924-0000-0000-0000-000000000002","role":"authenticated"}';

select throws_ok(
    $$ select create_list('24924924-0000-0000-0000-000000000207'::uuid, 'Lapsed', '', null, 'private', true, false, '[]'::jsonb) $$,
    'CT022',
    'list_limit_reached',
    'a lapsed subscriber over the limit can''t create another List'
);

select lives_ok(
    $$ select save_entry('24924924-0000-0000-0000-000000000210'::uuid, '24924924-0000-0000-0000-000000000206'::uuid,
                         'Kept', null, '[]'::jsonb) $$,
    'but keeps adding to every List it made while subscribed'
);

select * from finish();
rollback;
