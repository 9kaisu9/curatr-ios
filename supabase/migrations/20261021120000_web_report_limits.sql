-- #113: anonymous web Reports -- a Share Link's (#93) and a Profile's (#94) -- enter only through
-- the Worker, rate-limited and capped, with the reporter's IP kept for 30 days (#24's resolution,
-- §4 and §8; the privacy policy's Reports line). ADR-0011 is why.
--
-- - `submit_share_link_report` and `submit_profile_report` stop answering `anon`. Anyone holding
--   the publishable key could call them in any volume, and an IP they passed would be whatever
--   they chose. Signed in, the app still calls both, unchanged.
-- - `submit_web_share_link_report` and `submit_web_profile_report` are their Worker-side twins,
--   callable by service_role alone: the `submit-web-report` Edge Function calls them once it has
--   checked the Worker's shared secret, passing the visitor's `CF-Connecting-IP`. Each answers
--   null for a Report a limit drops, so the Worker can show its usual confirmation.
-- - `report.reporter_ip` holds that IP, and only for those Reports. Like the rest of `report`,
--   it's readable by operators alone. `clear_old_reporter_ips` forgets it after 30 days, daily.

alter table report add column reporter_ip inet;

-- What the limits count: an IP's Reports in the last hour, a Share Link's or a Profile's in the
-- last day. Partial, since every other Report has no IP.
create index report_reporter_ip_idx on report (reporter_ip, created_at)
    where reporter_ip is not null;
create index report_web_share_link_token_idx on report (share_link_token, created_at)
    where reporter_ip is not null;

-- Data, not code, as `grant_link_lifetime` is: changed with one UPDATE, no deploy.
alter table app_config add column web_report_hourly_limit_per_ip integer not null default 5;
alter table app_config add column web_report_daily_cap_per_subject integer not null default 50;

revoke execute on function submit_share_link_report(text, uuid, report_category, text) from anon;
revoke execute on function submit_profile_report(text, report_category, text) from anon;

-- Whether a web Report from `p_reporter_ip` about `p_subject_account_id` -- through Share Link
-- `p_share_link_token`, or on its Profile when that's null -- would break a limit. Serialised per
-- IP and per subject, so a burst of simultaneous submissions can't all count the same Reports
-- before them. Always IP first, then subject, so two callers never wait on each other in a cycle.
create or replace function web_report_over_limit(
    p_reporter_ip inet,
    p_share_link_token text,
    p_subject_account_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    config app_config;
begin
    perform pg_advisory_xact_lock(hashtextextended('web_report_ip:' || host(p_reporter_ip), 0));
    perform pg_advisory_xact_lock(hashtextextended(
        'web_report_subject:' || coalesce(p_share_link_token, p_subject_account_id::text), 0));

    select * into config from app_config limit 1;

    return (
        select count(*) from report
        where reporter_ip = p_reporter_ip and created_at > now() - interval '1 hour'
    ) >= config.web_report_hourly_limit_per_ip
    or (
        select count(*) from report
        where reporter_ip is not null
          and created_at > now() - interval '1 day'
          and case when p_share_link_token is null
                   then list_id is null and subject_account_id = p_subject_account_id
                   else share_link_token = p_share_link_token end
    ) >= config.web_report_daily_cap_per_subject;
end;
$$;

revoke execute on function web_report_over_limit(inet, text, uuid) from public, anon, authenticated;

-- `submit_share_link_report` for a visitor the Worker vouches for: the same checks and the same
-- 'CT010' for a token or Entry that reaches nothing, then the limits, then the Report with its IP.
-- Null when a limit drops it.
create or replace function submit_web_share_link_report(
    p_token text,
    p_entry_id uuid,
    p_category report_category,
    p_details text,
    p_reporter_ip inet
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    target list;
    details text;
    report_id uuid;
begin
    select l.* into target
    from share_link s
    join list l on l.id = s.list_id
    where s.token = p_token;

    if target.id is null or (p_entry_id is not null and not exists (
        select 1 from entry where id = p_entry_id and list_id = target.id and deleted_at is null
    )) then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    details := checked_report_details(p_details);

    if web_report_over_limit(p_reporter_ip, p_token, target.account_id) then
        return null;
    end if;

    insert into report (
        category, details, list_id, entry_id, subject_account_id, share_link_token, reporter_ip
    )
    values (p_category, details, target.id, p_entry_id, target.account_id, p_token, p_reporter_ip)
    returning id into report_id;

    return report_id;
end;
$$;

revoke execute on function submit_web_share_link_report(text, uuid, report_category, text, inet) from public, anon, authenticated;
grant execute on function submit_web_share_link_report(text, uuid, report_category, text, inet) to service_role;

-- `submit_profile_report` for a visitor the Worker vouches for, likewise.
create or replace function submit_web_profile_report(
    p_handle text,
    p_category report_category,
    p_details text,
    p_reporter_ip inet
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    subject uuid;
    details text;
    report_id uuid;
begin
    select account_id into subject from profile where handle = lower(p_handle);

    if subject is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    details := checked_report_details(p_details);

    if web_report_over_limit(p_reporter_ip, null, subject) then
        return null;
    end if;

    insert into report (category, details, subject_account_id, reporter_ip)
    values (p_category, details, subject, p_reporter_ip)
    returning id into report_id;

    return report_id;
end;
$$;

revoke execute on function submit_web_profile_report(text, report_category, text, inet) from public, anon, authenticated;
grant execute on function submit_web_profile_report(text, report_category, text, inet) to service_role;

-- The privacy policy's promise: a reporter's IP is gone 30 days after their Report. The Report
-- itself stays.
create or replace function clear_old_reporter_ips()
returns void
language sql
volatile
set search_path = public
as $$
    update report set reporter_ip = null
    where reporter_ip is not null and created_at < now() - interval '30 days';
$$;

revoke execute on function clear_old_reporter_ips() from public, anon, authenticated;

select cron.schedule('clear-old-reporter-ips', '41 3 * * *', 'select public.clear_old_reporter_ips()');
