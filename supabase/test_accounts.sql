-- Test Accounts beyond seed.sql's two, one per Voice Entry Entitlement state (#92), each owning a
-- List so Add Entry -- where the allowance shows -- is one tap away. Applied after seed.sql on a
-- local `supabase db reset`, and run by hand against the deployed project:
--
--     supabase db query --linked -f supabase/test_accounts.sql
--
-- Unlike seed.sql this file is safe on a deployed project: it only ever adds these fixed ids, and
-- every statement can be re-run. Re-running it in a new month tops each Account's usage back up to
-- its state. The password is seed.sql's local-dev one, guarding nothing but test data; the app's
-- DEBUG-only sign-in picker (`DebugTestAccount`) lists every Account here.
--
--   trial-spent@example.com       Trial Grant spent, no subscription -> the paywall
--   subscriber@example.com        subscribed, 3 of 100 used this month
--   subscriber-spent@example.com  subscribed, all 100 used this month -> "resets on the 1st"
--   new@example.com               owns no List, Trial Grant untouched -> first run's Starters (#179)
--
-- new@example.com is put back to that state on every run: its Lists and Voice Entry usage go.
--
-- And other@example.com (seed.sql) gets edit access to owner@example.com's Restaurants List, so a
-- Voice Entry into a List someone else owns -- charged to whoever speaks it -- can be tried.

insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    created_at, updated_at,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token
)
select
    '00000000-0000-0000-0000-000000000000', seeded.id, 'authenticated', 'authenticated', seeded.email,
    extensions.crypt('curatr-local-dev', extensions.gen_salt('bf')), now(), now(), now(),
    '', '', '', '', '', '', '', ''
from (values
    ('44444444-4444-4444-4444-444444444444'::uuid, 'trial-spent@example.com'),
    ('55555555-5555-5555-5555-555555555555'::uuid, 'subscriber@example.com'),
    ('66666666-6666-6666-6666-666666666666'::uuid, 'subscriber-spent@example.com'),
    ('77777777-7777-7777-7777-777777777777'::uuid, 'new@example.com')
) as seeded (id, email)
on conflict (id) do nothing;

-- GoTrue resolves a password grant through auth.identities (see seed.sql).
insert into auth.identities (user_id, provider, provider_id, identity_data, last_sign_in_at, created_at, updated_at)
select
    u.id, 'email', u.id::text,
    jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
    now(), now(), now()
from auth.users u
where u.id in (
    '44444444-4444-4444-4444-444444444444',
    '55555555-5555-5555-5555-555555555555',
    '66666666-6666-6666-6666-666666666666',
    '77777777-7777-7777-7777-777777777777'
)
on conflict (provider_id, provider) do nothing;

select create_profile(seeded.id, seeded.name)
from (values
    ('44444444-4444-4444-4444-444444444444'::uuid, 'Tess Trialspent'),
    ('55555555-5555-5555-5555-555555555555'::uuid, 'Sam Subscriber'),
    ('66666666-6666-6666-6666-666666666666'::uuid, 'Sully Spent'),
    ('77777777-7777-7777-7777-777777777777'::uuid, 'Nina New')
) as seeded (id, name)
where not exists (select 1 from profile where account_id = seeded.id);

-- One List each, with one Text Field.
insert into list (id, account_id, name, description, visibility, rating_enabled, rating_required)
values
    ('44444444-4444-4444-4444-000000000001', '44444444-4444-4444-4444-444444444444', 'Coffee Spots', 'Trial Grant spent', 'private', true, false),
    ('55555555-5555-5555-5555-000000000001', '55555555-5555-5555-5555-555555555555', 'Bookshops', 'Subscribed', 'private', true, false),
    ('66666666-6666-6666-6666-000000000001', '66666666-6666-6666-6666-666666666666', 'Wine Bars', 'Subscribed, this month spent', 'private', true, false)
on conflict (id) do nothing;

insert into field (id, list_id, type, name, position)
values
    ('44444444-4444-4444-4444-0000000000f1', '44444444-4444-4444-4444-000000000001', 'text', 'Notes', 0),
    ('55555555-5555-5555-5555-0000000000f1', '55555555-5555-5555-5555-000000000001', 'text', 'Notes', 0),
    ('66666666-6666-6666-6666-0000000000f1', '66666666-6666-6666-6666-000000000001', 'text', 'Notes', 0)
on conflict (id) do nothing;

-- Subscriptions, as `record-subscription` would record them after a verified purchase, good for
-- ten years. 'Xcode' marks them as not bought from Apple.
select record_app_store_subscription(
    seeded.id, seeded.original_transaction_id, 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '10 years', null, null, now()
)
from (values
    ('55555555-5555-5555-5555-555555555555'::uuid, 'test-account-subscriber'),
    ('66666666-6666-6666-6666-666666666666'::uuid, 'test-account-subscriber-spent')
) as seeded (id, original_transaction_id)
where not exists (
    select 1 from app_store_subscription s
    where s.account_id = seeded.id and s.revoked_at is null and s.expires_at > now()
);

-- Usage, topped up to each state: the Trial Grant counts every Voice Entry ever, a subscription
-- only this month's (UTC).
insert into voice_entry_usage (account_id)
select target.id
from (values
    ('44444444-4444-4444-4444-444444444444'::uuid, (select voice_entry_trial_grant from app_config), false),
    ('55555555-5555-5555-5555-555555555555'::uuid, 3, true),
    ('66666666-6666-6666-6666-666666666666'::uuid, (select voice_entry_monthly_allowance from app_config), true)
) as target (id, wanted, this_month_only),
lateral generate_series(
    1,
    greatest(target.wanted - (
        select count(*)::int from voice_entry_usage u
        where u.account_id = target.id
          and (not target.this_month_only or u.created_at >= date_trunc('month', now(), 'UTC'))
    ), 0)
);

-- other@example.com may edit owner@example.com's Restaurants List.
insert into list_grant (list_id, account_id, permission)
select '33333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'edit'
where exists (select 1 from list where id = '33333333-3333-3333-3333-333333333333')
on conflict (list_id, account_id) do nothing;

-- new@example.com back to a brand-new Account: no Lists, no Voice Entries spent.
delete from list where account_id = '77777777-7777-7777-7777-777777777777';
delete from voice_entry_usage where account_id = '77777777-7777-7777-7777-777777777777';
