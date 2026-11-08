-- #92: an Account's Voice Entry allowance, as `voice_entry_allowance` derives it from the usage
-- ledger and the App Store subscription the server has verified -- the one place the rule lives,
-- read by both metered Edge Functions and, through `my_voice_entry_allowance`, by the app.
-- Run with `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql.
begin;
create extension if not exists pgtap;

select plan(16);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '92929292-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'fresh@test.local'),
    ('00000000-0000-0000-0000-000000000000', '92929292-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'subscriber@test.local'),
    ('00000000-0000-0000-0000-000000000000', '92929292-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'second@test.local');

select results_eq(
    $$ select kind, allowance, used, remaining, resets_at
       from voice_entry_allowance('92929292-0000-0000-0000-000000000001') $$,
    $$ values ('trial_grant'::text, 20, 0, 20, null::timestamptz) $$,
    'a new Account with no subscription holds its whole Trial Grant, which never resets'
);

insert into voice_entry_usage (account_id, created_at)
values
    ('92929292-0000-0000-0000-000000000001', now() - interval '400 days'),
    ('92929292-0000-0000-0000-000000000001', now() - interval '40 days'),
    ('92929292-0000-0000-0000-000000000001', now());

select results_eq(
    $$ select kind, allowance, used, remaining
       from voice_entry_allowance('92929292-0000-0000-0000-000000000001') $$,
    $$ values ('trial_grant'::text, 20, 3, 17) $$,
    'every Voice Entry the Account has ever made is spent from the Trial Grant, however long ago'
);

-- A subscriber: one Voice Entry last month, two this month.
insert into voice_entry_usage (account_id, created_at)
values
    ('92929292-0000-0000-0000-000000000002', date_trunc('month', now(), 'UTC') - interval '1 second'),
    ('92929292-0000-0000-0000-000000000002', date_trunc('month', now(), 'UTC')),
    ('92929292-0000-0000-0000-000000000002', now());

select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000002', 'otx-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '20 days', null, null, now()
);

select results_eq(
    $$ select kind, allowance, used, remaining, resets_at
       from voice_entry_allowance('92929292-0000-0000-0000-000000000002') $$,
    $$ values ('monthly'::text, 100, 2, 98, date_trunc('month', now(), 'UTC') + interval '1 month') $$,
    'a subscriber holds 100 Voice Entries this calendar month (UTC), counting only this month''s'
);

select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000002', 'otx-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() - interval '1 day', now() + interval '5 days', null, now() + interval '1 second'
);

select is(
    (select kind from voice_entry_allowance('92929292-0000-0000-0000-000000000002')),
    'monthly',
    'a subscription past its expiry but inside Apple''s billing grace period still holds the monthly allowance'
);

select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000002', 'otx-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() - interval '1 day', null, null, now() + interval '2 seconds'
);

select results_eq(
    $$ select kind, allowance, used, remaining
       from voice_entry_allowance('92929292-0000-0000-0000-000000000002') $$,
    $$ values ('trial_grant'::text, 20, 3, 17) $$,
    'a lapsed subscriber is back on whatever is left of the Trial Grant, counted over every Voice Entry'
);

select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000002', 'otx-2', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '20 days', null, now(), now() + interval '3 seconds'
);

select is(
    (select kind from voice_entry_allowance('92929292-0000-0000-0000-000000000002')),
    'trial_grant',
    'a refunded or revoked subscription buys nothing, even before it would have expired'
);

insert into voice_entry_usage (account_id)
select '92929292-0000-0000-0000-000000000001' from generate_series(1, 30);

select is(
    (select remaining from voice_entry_allowance('92929292-0000-0000-0000-000000000001')),
    0,
    'an overspent Trial Grant has none remaining, never a negative count'
);

-- Signatures: newest wins.
select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000003', 'otx-3', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() + interval '30 days', null, null, now()
);
select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000003', 'otx-3', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
    now() - interval '1 day', null, null, now() - interval '1 minute'
);

select is(
    (select kind from voice_entry_allowance('92929292-0000-0000-0000-000000000003')),
    'monthly',
    'a transaction Apple signed before the one already recorded changes nothing, however late it arrives'
);

-- The same App Store subscription, resubscribed under the second Account's token.
select record_app_store_subscription(
    '92929292-0000-0000-0000-000000000002', 'otx-3', 'io.curatr.Curatr.subscription.annual', 'Xcode',
    now() + interval '365 days', null, null, now() + interval '1 minute'
);

select results_eq(
    $$ select (select kind from voice_entry_allowance('92929292-0000-0000-0000-000000000002')),
              (select kind from voice_entry_allowance('92929292-0000-0000-0000-000000000003')) $$,
    $$ values ('monthly'::text, 'trial_grant'::text) $$,
    'an App Store subscription newly signed for another Account buys for that Account, and stops buying for the first'
);

-- What an Account can reach itself.
set role authenticated;
set request.jwt.claims to '{"sub":"92929292-0000-0000-0000-000000000002","role":"authenticated"}';

select results_eq(
    $$ select kind, allowance, used, remaining from my_voice_entry_allowance() $$,
    $$ values ('monthly'::text, 100, 2, 98) $$,
    'an Account reads its own Voice Entry allowance'
);

select throws_ok(
    $$ select 1 from app_store_subscription $$,
    '42501',
    null,
    'an Account cannot read subscription rows directly, not even its own'
);

select throws_ok(
    $$ select record_app_store_subscription(
        '92929292-0000-0000-0000-000000000002', 'otx-forged', 'io.curatr.Curatr.subscription.monthly', 'Xcode',
        now() + interval '1000 days', null, null, now() + interval '1 hour') $$,
    '42501',
    null,
    'an Account cannot record a subscription for itself'
);

select throws_ok(
    $$ select * from voice_entry_allowance('92929292-0000-0000-0000-000000000001') $$,
    '42501',
    null,
    'an Account cannot read another Account''s allowance'
);

reset role;
set role anon;

select throws_ok(
    $$ select * from my_voice_entry_allowance() $$,
    '42501',
    null,
    'without an Account there is no allowance to read'
);

reset role;

select is(
    (select monthly_allowance from voice_entry_allowance('92929292-0000-0000-0000-000000000001')),
    100,
    'an Account on its Trial Grant is told what a subscription would buy, from data rather than the app'
);

select is(
    (select voice_entry_monthly_allowance from app_config),
    100,
    'the monthly allowance default is 100, per #7'
);

select * from finish();
rollback;
