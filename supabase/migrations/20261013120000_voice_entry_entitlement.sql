-- #92: the Voice Entry dimension of an Account's Entitlement, whole. #67 shipped only the Trial
-- Grant; this adds what a subscription buys -- 100 Voice Entries a calendar month, UTC (#7) -- and
-- derives either from the one usage ledger, never a maintained counter (#7).
--
-- `voice_entry_allowance` is the single place the rule lives. Both metered Edge Functions ask it
-- before spending anything, and the app reads its own through `my_voice_entry_allowance` -- an
-- advisory copy only, since the server is authoritative (CONTEXT.md).
--
-- Only the `record-subscription` Edge Function writes `app_store_subscription`, and only after
-- checking Apple's signature on the transaction and that its `appAccountToken` is the calling
-- Account. App Store Server Notifications -- a refund or revocation while the app is closed -- are
-- a follow-up; until then the row changes only when the app posts what StoreKit tells it.

alter table app_config add column voice_entry_monthly_allowance integer not null default 100;

-- One row per Account: the subscription Apple says it holds, as last verified. Cascades from
-- `auth.users`, so Account Deletion leaves nothing to reconcile a late App Store notification
-- against (#95). `original_transaction_id` is unique because one App Store subscription buys for
-- one Account at a time.
create table app_store_subscription (
    account_id uuid primary key references auth.users (id) on delete cascade,
    original_transaction_id text not null unique,
    product_id text not null,
    -- Apple's own: 'Production', 'Sandbox' or 'Xcode'.
    environment text not null,
    expires_at timestamptz not null,
    -- Apple's billing grace period, while it retries a failed renewal: paid until then (#7).
    grace_period_expires_at timestamptz,
    -- A refund or revocation: buys nothing from this moment on (#7).
    revoked_at timestamptz,
    -- When Apple signed what this row was last recorded from, so an older transaction posted late
    -- can't overwrite a newer one.
    signed_at timestamptz not null,
    updated_at timestamptz not null default now()
);

alter table app_store_subscription enable row level security;
revoke all on app_store_subscription from anon, authenticated;

create or replace function account_is_subscribed(p_account_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1 from app_store_subscription
        where account_id = p_account_id
          and revoked_at is null
          and greatest(expires_at, coalesce(grace_period_expires_at, expires_at)) > now()
    );
$$;

revoke execute on function account_is_subscribed(uuid) from public, anon, authenticated;

-- Records what Apple signed. Newest signature wins: anything signed before the row's current
-- `signed_at` is ignored. A subscription that now carries another Account's token -- the same
-- Apple ID resubscribing while signed in to a different Curatr Account -- moves to that Account.
create or replace function record_app_store_subscription(
    p_account_id uuid,
    p_original_transaction_id text,
    p_product_id text,
    p_environment text,
    p_expires_at timestamptz,
    p_grace_period_expires_at timestamptz,
    p_revoked_at timestamptz,
    p_signed_at timestamptz
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    delete from app_store_subscription
    where original_transaction_id = p_original_transaction_id
      and account_id <> p_account_id
      and signed_at <= p_signed_at;

    insert into app_store_subscription (
        account_id, original_transaction_id, product_id, environment,
        expires_at, grace_period_expires_at, revoked_at, signed_at
    )
    values (
        p_account_id, p_original_transaction_id, p_product_id, p_environment,
        p_expires_at, p_grace_period_expires_at, p_revoked_at, p_signed_at
    )
    on conflict (account_id) do update set
        original_transaction_id = excluded.original_transaction_id,
        product_id = excluded.product_id,
        environment = excluded.environment,
        expires_at = excluded.expires_at,
        grace_period_expires_at = excluded.grace_period_expires_at,
        revoked_at = excluded.revoked_at,
        signed_at = excluded.signed_at,
        updated_at = now()
    where app_store_subscription.signed_at <= excluded.signed_at;
end;
$$;

revoke execute on function record_app_store_subscription(uuid, text, text, text, timestamptz, timestamptz, timestamptz, timestamptz)
    from public, anon, authenticated;

-- `kind` is 'trial_grant' or 'monthly'. `resets_at` is null for the Trial Grant, which never
-- refreshes, and the first instant of next month (UTC) for a monthly allowance.
-- `monthly_allowance` is what a subscription buys, whichever kind this is, so the paywall can say
-- so without the number living in the app (CONTEXT.md, Entitlement).
--
-- Subscribed, every Voice Entry this month counts against the 100, whatever paid for it -- one
-- ledger, one count. Not subscribed, every Voice Entry ever made counts against the Trial Grant,
-- so a lapsed subscriber is rarely left with any.
create or replace function voice_entry_allowance(p_account_id uuid)
returns table (kind text, allowance integer, used integer, remaining integer, resets_at timestamptz, monthly_allowance integer)
language sql
stable
security definer
set search_path = public
as $$
    with month_start as (
        select date_trunc('month', now(), 'UTC') as at
    ), rule as (
        select
            case when account_is_subscribed(p_account_id) then 'monthly' else 'trial_grant' end as kind,
            case when account_is_subscribed(p_account_id)
                then voice_entry_monthly_allowance else voice_entry_trial_grant end as allowance,
            voice_entry_monthly_allowance as monthly_allowance
        from app_config
        limit 1
    ), spent as (
        select count(*)::integer as used
        from voice_entry_usage, rule, month_start
        where account_id = p_account_id
          and (rule.kind = 'trial_grant' or created_at >= month_start.at)
    )
    select
        rule.kind,
        rule.allowance,
        spent.used,
        greatest(rule.allowance - spent.used, 0),
        case when rule.kind = 'monthly' then month_start.at + interval '1 month' end,
        rule.monthly_allowance
    from rule, spent, month_start;
$$;

revoke execute on function voice_entry_allowance(uuid) from public, anon, authenticated;

-- The app's own read: the calling Account's allowance and nobody else's. No Account, nothing.
create or replace function my_voice_entry_allowance()
returns table (kind text, allowance integer, used integer, remaining integer, resets_at timestamptz, monthly_allowance integer)
language sql
stable
security definer
set search_path = public
as $$
    select * from voice_entry_allowance(auth.uid()) where auth.uid() is not null;
$$;

revoke execute on function my_voice_entry_allowance() from public, anon;
grant execute on function my_voice_entry_allowance() to authenticated;
