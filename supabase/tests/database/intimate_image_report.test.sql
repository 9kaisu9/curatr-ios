-- SQL-level test suite for #197's Report flow (#189): the intimate image Report. It needs its s.20A
-- declarations and a contact address, is never dropped, and holds the Entry at once -- gone from
-- everyone but the List's owner, Photos and all -- unless its reporter is over the hourly limit.
-- Run with `supabase test db`. Fixtures are self-contained, independent of supabase/seed.sql, per
-- #63's precedent.
--
-- Accounts: 01 owns a Public List (L1) with Entries E1 (with a Photo), E2 and E3; 02 holds an edit
-- grant on L1 and reports from the app.
begin;
create extension if not exists pgtap;

select plan(30);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '18918918-9189-1891-8918-918918918901', 'authenticated', 'authenticated', 'owner@intimate-image.test'),
    ('00000000-0000-0000-0000-000000000000', '18918918-9189-1891-8918-918918918902', 'authenticated', 'authenticated', 'editor@intimate-image.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon, service_role;

set role authenticated;
set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918901","role":"authenticated"}';
select create_list('18918918-9189-1891-8918-918918918910'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
select save_entry('18918918-9189-1891-8918-918918918921'::uuid, '18918918-9189-1891-8918-918918918910'::uuid, 'One', null, '[]'::jsonb);
select save_entry('18918918-9189-1891-8918-918918918922'::uuid, '18918918-9189-1891-8918-918918918910'::uuid, 'Two', null, '[]'::jsonb);
select save_entry('18918918-9189-1891-8918-918918918923'::uuid, '18918918-9189-1891-8918-918918918910'::uuid, 'Three', null, '[]'::jsonb);
insert into remembered values
    ('edit_link', create_grant_link('18918918-9189-1891-8918-918918918910'::uuid, 'edit'));

set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918902","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'edit_link'));

reset role;
reset request.jwt.claims;
insert into photo (id, entry_id) values ('18918918-9189-1891-8918-918918918931', '18918918-9189-1891-8918-918918918921');
insert into remembered select 'token', token from share_link where list_id = '18918918-9189-1891-8918-918918918910';

-- ---------------------------------------------------------------------------------------------
-- From the web: the declarations, then the hold
-- ---------------------------------------------------------------------------------------------

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';

select throws_ok(
    $$ select submit_web_intimate_image_report((select value from remembered where key = 'token'), '18918918-9189-1891-8918-918918918921', 'subject', false, 'me@example.com', '', '203.0.113.10') $$,
    'CT014', 'an intimate image Report needs its declarations',
    'the declarations are required'
);
select throws_ok(
    $$ select submit_web_intimate_image_report((select value from remembered where key = 'token'), '18918918-9189-1891-8918-918918918921', 'neighbour', true, 'me@example.com', '', '203.0.113.10') $$,
    'CT014', null,
    'the reporter is the person shown or acting for them, nothing else'
);
select throws_ok(
    $$ select submit_web_intimate_image_report((select value from remembered where key = 'token'), '18918918-9189-1891-8918-918918918921', 'subject', true, 'not an address', '', '203.0.113.10') $$,
    'CT014', 'that is not an email address',
    'a contact address is required'
);
select throws_ok(
    $$ select submit_web_intimate_image_report('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', '18918918-9189-1891-8918-918918918921', 'subject', true, 'me@example.com', '', '203.0.113.10') $$,
    'CT010', 'no such link',
    'a token that reaches nothing is a dead link'
);
select lives_ok(
    $$ insert into remembered values ('web_report', submit_web_intimate_image_report((select value from remembered where key = 'token'), '18918918-9189-1891-8918-918918918921', 'subject', true, '  me@example.com ', '', '203.0.113.10')) $$,
    'a complete intimate image Report is accepted'
);

reset role;
reset request.jwt.claims;
select results_eq(
    $$ select category::text, entry_id, reporter_email, subject_role, declared_at is not null, details from report where id = (select value from remembered where key = 'web_report')::uuid $$,
    $$ values ('intimate_image', '18918918-9189-1891-8918-918918918921'::uuid, 'me@example.com', 'subject', true, 'No details given.') $$,
    'it records the Entry, the declarations and the address; details are optional'
);
select is(
    (select report_id::text from entry_hold where entry_id = '18918918-9189-1891-8918-918918918921'),
    (select value from remembered where key = 'web_report'),
    'and holds the Entry at once'
);
select throws_ok(
    $$ insert into report (category, details, list_id, subject_account_id) values ('intimate_image', 'x', '18918918-9189-1891-8918-918918918910', '18918918-9189-1891-8918-918918918901') $$,
    '23514', null,
    'an intimate image Report can never be recorded without its declarations'
);

-- ---------------------------------------------------------------------------------------------
-- Who no longer sees a held Entry
-- ---------------------------------------------------------------------------------------------

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select is(
    (select jsonb_agg(e ->> 'name' order by e ->> 'name') from jsonb_array_elements(open_share_link((select value from remembered where key = 'token')) -> 'entries') e),
    '["Three", "Two"]'::jsonb,
    'the Share Link page no longer shows it'
);

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select is(
    (select count(*)::int from share_link_photo_ids((select value from remembered where key = 'token'), array['18918918-9189-1891-8918-918918918931'::uuid])),
    0,
    'nor signs its Photo for the web'
);

set role authenticated;
set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918902","role":"authenticated"}';
select is(
    (select count(*)::int from entry where id = '18918918-9189-1891-8918-918918918921'),
    0,
    'an edit grant-holder can''t read it'
);
select is(
    (select count(*)::int from photo where id = '18918918-9189-1891-8918-918918918931'),
    0,
    'nor its Photo row'
);
select ok(
    not can_view_photo('18918918-9189-1891-8918-918918918931'),
    'nor its Photo''s bytes'
);
select is(
    jsonb_array_length(load_entries('18918918-9189-1891-8918-918918918910')),
    2,
    'its List loads without it'
);

set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918901","role":"authenticated"}';
select is(
    (select e -> 'held' from jsonb_array_elements(load_entries('18918918-9189-1891-8918-918918918910')) e where e ->> 'name' = 'One'),
    'true'::jsonb,
    'the owner still sees it, marked held'
);
select is(
    (select e -> 'held' from jsonb_array_elements(load_entries('18918918-9189-1891-8918-918918918910')) e where e ->> 'name' = 'Two'),
    'false'::jsonb,
    'and every other Entry not held'
);
select ok(can_view_photo('18918918-9189-1891-8918-918918918931'), 'and its Photo');

-- ---------------------------------------------------------------------------------------------
-- From the app
-- ---------------------------------------------------------------------------------------------

set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918902","role":"authenticated"}';
select throws_ok(
    $$ select submit_intimate_image_report('18918918-9189-1891-8918-918918918910', '18918918-9189-1891-8918-918918918921', 'subject', true, 'ed@example.com', null) $$,
    'CT005', null,
    'an Entry already held is out of reach'
);
select lives_ok(
    $$ select submit_intimate_image_report('18918918-9189-1891-8918-918918918910', '18918918-9189-1891-8918-918918918922', 'acting_for_subject', true, 'ed@example.com', 'My sister.') $$,
    'anyone who can see an Entry can report it from the app, acting for the person shown'
);
select throws_ok(
    $$ select submit_report('18918918-9189-1891-8918-918918918910', '18918918-9189-1891-8918-918918918923', 'intimate_image', 'Bypassing the declarations') $$,
    '23514', null,
    'the ordinary Report can''t carry the category without its declarations'
);
reset role;
reset request.jwt.claims;
select ok(
    exists (select 1 from entry_hold where entry_id = '18918918-9189-1891-8918-918918918922'),
    'which holds it too'
);

-- ---------------------------------------------------------------------------------------------
-- Never dropped, but over the limit holds nothing
-- ---------------------------------------------------------------------------------------------

update app_config set web_report_hourly_limit_per_ip = 1;
set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
select isnt(
    submit_web_intimate_image_report((select value from remembered where key = 'token'), '18918918-9189-1891-8918-918918918923', 'subject', true, 'me@example.com', 'Again', '203.0.113.10'),
    null,
    'over the hourly limit, an intimate image Report is still recorded'
);
reset role;
reset request.jwt.claims;
select ok(
    not exists (select 1 from entry_hold where entry_id = '18918918-9189-1891-8918-918918918923'),
    'but holds nothing, so false Reports can''t hide Entries in bulk'
);

-- ---------------------------------------------------------------------------------------------
-- The operator
-- ---------------------------------------------------------------------------------------------

select lives_ok($$ select lift_entry_hold('18918918-9189-1891-8918-918918918921') $$, 'an operator can lift a hold');
set role anon;
set request.jwt.claims to '{"role":"anon"}';
select ok(
    open_share_link((select value from remembered where key = 'token')) -> 'entries' @> '[{"name": "One"}]',
    'and the Entry is seen again'
);
reset role;
reset request.jwt.claims;
select lives_ok($$ select hold_entry('18918918-9189-1891-8918-918918918923') $$, 'or hold an Entry by hand');
select ok(exists (select 1 from entry_hold where entry_id = '18918918-9189-1891-8918-918918918923'), 'which holds it');

set role authenticated;
set request.jwt.claims to '{"sub":"18918918-9189-1891-8918-918918918902","role":"authenticated"}';
select throws_ok($$ select lift_entry_hold('18918918-9189-1891-8918-918918918922') $$, '42501', null, 'no Account can lift a hold');
select throws_ok($$ select hold_entry('18918918-9189-1891-8918-918918918921') $$, '42501', null, 'nor place one');
select throws_ok($$ select * from entry_hold $$, '42501', null, 'nor read which Entries are held');

select * from finish();
rollback;
