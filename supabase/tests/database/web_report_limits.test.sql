-- SQL-level test suite for #113: anonymous web Reports enter only through the Worker, by way of the
-- `submit-web-report` Edge Function as service_role, which records the visitor's IP, holds them to
-- a per-IP hourly limit and a per-subject daily cap, and forgets the IP after 30 days. Run with
-- `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per #63's
-- precedent.
--
-- Accounts: 01 owns a Public List and holds a Handle; 02 is a signed-in reporter.
begin;
create extension if not exists pgtap;

select plan(31);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '11311311-3113-1131-1311-311311311301', 'authenticated', 'authenticated', 'owner@web-report.test'),
    ('00000000-0000-0000-0000-000000000000', '11311311-3113-1131-1311-311311311302', 'authenticated', 'authenticated', 'reporter@web-report.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon, service_role;

set role authenticated;
set request.jwt.claims to '{"sub":"11311311-3113-1131-1311-311311311301","role":"authenticated"}';
select ensure_profile('Web Reported');
select create_list('11311311-3113-1131-1311-311311311310'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
insert into entry (id, list_id, name)
values ('11311311-3113-1131-1311-311311311320', '11311311-3113-1131-1311-311311311310', 'Reported Entry');

reset role;
reset request.jwt.claims;
insert into remembered
select 'token', token from share_link where list_id = '11311311-3113-1131-1311-311311311310';
insert into remembered
select 'handle', handle from profile where account_id = '11311311-3113-1131-1311-311311311301';

-- ---------------------------------------------------------------------------------------------
-- Nobody without an Account reaches the report RPCs directly any more
-- ---------------------------------------------------------------------------------------------

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok(
    $$ select submit_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Direct.') $$,
    '42501', null,
    'a visitor cannot report through a Share Link by calling PostgREST directly'
);
select throws_ok(
    $$ select submit_profile_report((select value from remembered where key = 'handle'), 'other', 'Direct.') $$,
    '42501', null,
    'nor report a Profile directly'
);
select throws_ok(
    $$ select submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Forged.', '203.0.113.1') $$,
    '42501', null,
    'nor reach the Worker''s path, naming any IP it likes'
);
select throws_ok(
    $$ select submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Forged.', '203.0.113.1') $$,
    '42501', null,
    'for a Profile either'
);
select throws_ok(
    $$ select clear_old_reporter_ips() $$,
    '42501', null,
    'nor run the IP retention sweep'
);

-- ---------------------------------------------------------------------------------------------
-- Signed in, the app's reporting is unchanged
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"11311311-3113-1131-1311-311311311302","role":"authenticated"}';
select lives_ok(
    $$ insert into remembered values ('app_link_report',
        submit_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Signed in.')) $$,
    'a signed-in Account still reports through a Share Link'
);
select lives_ok(
    $$ insert into remembered values ('app_profile_report',
        submit_profile_report((select value from remembered where key = 'handle'), 'other', 'Signed in.')) $$,
    'and still reports a Profile'
);
select throws_ok(
    $$ select submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Forged.', '203.0.113.1') $$,
    '42501', null,
    'but cannot reach the Worker''s path'
);

reset role;
reset request.jwt.claims;
select is(
    (select count(*)::int from report
     where id in (select value::uuid from remembered where key in ('app_link_report', 'app_profile_report'))
       and reporter_ip is null
       and reporter_account_id = '11311311-3113-1131-1311-311311311302'),
    2,
    'an in-app Report records who sent it, and no IP'
);

-- ---------------------------------------------------------------------------------------------
-- The Worker's path, as service_role
-- ---------------------------------------------------------------------------------------------

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select lives_ok(
    $$ insert into remembered values ('web_entry_report', submit_web_share_link_report(
        (select value from remembered where key = 'token'), '11311311-3113-1131-1311-311311311320'::uuid,
        'harassment', '  An Entry.  ', '203.0.113.1')) $$,
    'the Worker reports an Entry through a Share Link'
);
select lives_ok(
    $$ insert into remembered values ('web_profile_report', submit_web_profile_report(
        upper((select value from remembered where key = 'handle')), 'other', 'A Profile.', '2001:db8::1')) $$,
    'and a Profile, by its Handle in any case'
);
select throws_ok(
    $$ select submit_web_share_link_report('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', null, 'other', 'Guess.', '203.0.113.9') $$,
    'CT010', 'no such link',
    'a dead token is still the dead link''s answer'
);
select throws_ok(
    $$ select submit_web_share_link_report((select value from remembered where key = 'token'),
        '11311311-3113-1131-1311-311311311399'::uuid, 'other', 'Not here.', '203.0.113.9') $$,
    'CT010', 'no such link',
    'as is an Entry its List doesn''t hold'
);
select throws_ok(
    $$ select submit_web_profile_report('nobody_holds_this', 'other', 'Guess.', '203.0.113.9') $$,
    'CT010', 'no such link',
    'as is a Handle no Account holds'
);
select throws_ok(
    $$ select submit_web_profile_report((select value from remembered where key = 'handle'), 'other', '  ', '203.0.113.9') $$,
    'CT014', 'a Report needs an account of the problem',
    'a web Report still needs an account of the problem'
);

reset role;
reset request.jwt.claims;
select results_eq(
    $$ select category::text, details, list_id, entry_id, subject_account_id, share_link_token is not null,
              reporter_account_id, reporter_ip
       from report where id = (select value from remembered where key = 'web_entry_report')::uuid $$,
    $$ values ('harassment', 'An Entry.', '11311311-3113-1131-1311-311311311310'::uuid,
               '11311311-3113-1131-1311-311311311320'::uuid, '11311311-3113-1131-1311-311311311301'::uuid,
               true, null::uuid, '203.0.113.1'::inet) $$,
    'a web Report through a Share Link records what the old one did, plus the reporter''s IP'
);
select results_eq(
    $$ select list_id, entry_id, subject_account_id, reporter_account_id, reporter_ip
       from report where id = (select value from remembered where key = 'web_profile_report')::uuid $$,
    $$ values (null::uuid, null::uuid, '11311311-3113-1131-1311-311311311301'::uuid, null::uuid, '2001:db8::1'::inet) $$,
    'a web Report on a Profile records its subject and the reporter''s IP'
);

-- ---------------------------------------------------------------------------------------------
-- Limits: five an hour from one IP, fifty a day against one Share Link or Handle
-- ---------------------------------------------------------------------------------------------

select is(
    (select web_report_hourly_limit_per_ip from app_config),
    5,
    'one IP may send five web Reports an hour'
);
select is(
    (select web_report_daily_cap_per_subject from app_config),
    50,
    'and one Share Link or Handle takes fifty a day'
);

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
-- 203.0.113.1 has sent one already; four more fit in the hour, across subjects.
select submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Two.', '203.0.113.1');
select submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Three.', '203.0.113.1');
select submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Four.', '203.0.113.1');
select isnt(
    submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Five.', '203.0.113.1'),
    null,
    'the fifth Report from one IP within the hour is recorded'
);
select is(
    submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Six.', '203.0.113.1'),
    null,
    'the sixth is dropped, answering no Report'
);
select is(
    submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Seven.', '203.0.113.1'),
    null,
    'whatever it''s about'
);
select isnt(
    submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Elsewhere.', '203.0.113.2'),
    null,
    'while another IP still reports'
);

reset role;
reset request.jwt.claims;
select is(
    (select count(*)::int from report where reporter_ip = '203.0.113.1'),
    5,
    'a dropped Report leaves nothing behind'
);

-- An hour on, the IP's earlier Reports stop counting.
update report set created_at = now() - interval '61 minutes' where reporter_ip = '203.0.113.1';
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select isnt(
    submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Later.', '203.0.113.1'),
    null,
    'the hour is rolling: older Reports stop counting against the IP'
);

-- Fill the Share Link's day from many IPs: 50 web Reports in the last day, counting the ones above
-- still inside it.
reset role;
reset request.jwt.claims;
insert into remembered
select 'link_reports_so_far', count(*)::text from report
where share_link_token = (select value from remembered where key = 'token')
  and reporter_ip is not null and created_at > now() - interval '1 day';
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'Pile-on.',
    ('198.51.100.' || n)::inet)
from generate_series(1, 50 - (select value::int from remembered where key = 'link_reports_so_far')) n;
select is(
    submit_web_share_link_report((select value from remembered where key = 'token'), null, 'other', 'One too many.', '198.51.100.200'),
    null,
    'a Share Link''s 51st web Report in a day is dropped, from a fresh IP'
);
select isnt(
    submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Different subject.', '198.51.100.201'),
    null,
    'without capping the owner''s Profile'
);

reset role;
reset request.jwt.claims;
update app_config set web_report_daily_cap_per_subject = 2;
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select is(
    submit_web_profile_report((select value from remembered where key = 'handle'), 'other', 'Capped.', '198.51.100.202'),
    null,
    'a Handle''s daily cap holds too, read from app_config'
);

set role authenticated;
set request.jwt.claims to '{"sub":"11311311-3113-1131-1311-311311311302","role":"authenticated"}';
select isnt(
    submit_profile_report((select value from remembered where key = 'handle'), 'other', 'Still signed in.'),
    null,
    'the caps never stop a signed-in Account reporting in the app'
);

-- ---------------------------------------------------------------------------------------------
-- The IP is kept 30 days, the Report for good
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;
update report set created_at = now() - interval '31 days'
where id = (select value from remembered where key = 'web_entry_report')::uuid;
update report set created_at = now() - interval '29 days'
where id = (select value from remembered where key = 'web_profile_report')::uuid;
select clear_old_reporter_ips();

select results_eq(
    $$ select id::text, reporter_ip from report
       where id in (select value::uuid from remembered where key in ('web_entry_report', 'web_profile_report'))
       order by created_at $$,
    $$ values ((select value from remembered where key = 'web_entry_report'), null::inet),
              ((select value from remembered where key = 'web_profile_report'), '2001:db8::1'::inet) $$,
    'the sweep forgets a month-old Report''s IP, keeps the Report, and leaves a newer one''s IP'
);
select is(
    (select count(*)::int from cron.job where jobname = 'clear-old-reporter-ips'),
    1,
    'the sweep runs on a schedule'
);

select * from finish();
rollback;
