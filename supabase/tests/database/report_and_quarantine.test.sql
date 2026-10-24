-- SQL-level test suite for #93: a Report, submitted in the app or through a Share Link with no
-- Account, and the operator's two remedies above an owner deleting an Entry -- holding one Public
-- List Private, and Quarantining an Account. Run with `supabase test db`. Fixtures are
-- self-contained, independent of supabase/seed.sql, per #63's precedent.
--
-- Accounts: 01 is the one Quarantined, owning a Public List (L1, with Entry E1) and a Private one
-- (L2); 02 holds an edit grant on both; 03 Watches L1 through its Share Link; 04 is a stranger;
-- 05 owns a Public List L3 that 01 holds an edit grant on, and a Public List L4 an operator holds
-- Private.
begin;
create extension if not exists pgtap;

select plan(61);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '93939393-9393-9393-9393-939393939301', 'authenticated', 'authenticated', 'owner@report.test'),
    ('00000000-0000-0000-0000-000000000000', '93939393-9393-9393-9393-939393939302', 'authenticated', 'authenticated', 'editor@report.test'),
    ('00000000-0000-0000-0000-000000000000', '93939393-9393-9393-9393-939393939303', 'authenticated', 'authenticated', 'watcher@report.test'),
    ('00000000-0000-0000-0000-000000000000', '93939393-9393-9393-9393-939393939304', 'authenticated', 'authenticated', 'stranger@report.test'),
    ('00000000-0000-0000-0000-000000000000', '93939393-9393-9393-9393-939393939305', 'authenticated', 'authenticated', 'other@report.test');

create temp table remembered (key text primary key, value text) on commit drop;
grant all on remembered to authenticated, anon, service_role;

set role authenticated;

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select ensure_profile('Quarantine Candidate');
select set_handle('quarantinecandidate');
select create_list('93939393-9393-9393-9393-939393939310'::uuid, 'Public one', '', null, 'public', true, false, '[]'::jsonb);
select create_list('93939393-9393-9393-9393-939393939311'::uuid, 'Private one', '', null, 'private', true, false, '[]'::jsonb);
select save_entry('93939393-9393-9393-9393-939393939320'::uuid, '93939393-9393-9393-9393-939393939310'::uuid, 'Reported', null, '[]'::jsonb,
    '[{"id":"93939393-9393-9393-9393-939393939330","field_id":null,"position":0}]'::jsonb);
insert into remembered values
    ('l1_edit_link', create_grant_link('93939393-9393-9393-9393-939393939310'::uuid, 'edit')),
    ('l2_edit_link', create_grant_link('93939393-9393-9393-9393-939393939311'::uuid, 'edit')),
    ('l2_unclaimed_link', create_grant_link('93939393-9393-9393-9393-939393939311'::uuid, 'view'));

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939305","role":"authenticated"}';
select create_list('93939393-9393-9393-9393-939393939312'::uuid, 'Shared with the candidate', '', null, 'public', true, false, '[]'::jsonb);
select create_list('93939393-9393-9393-9393-939393939313'::uuid, 'To be held', '', null, 'public', true, false, '[]'::jsonb);
select create_list('93939393-9393-9393-9393-939393939314'::uuid, 'Already private', '', null, 'private', true, false, '[]'::jsonb);
select save_entry('93939393-9393-9393-9393-939393939321'::uuid, '93939393-9393-9393-9393-939393939312'::uuid, 'Elsewhere', null, '[]'::jsonb);
insert into remembered values
    ('l3_edit_link', create_grant_link('93939393-9393-9393-9393-939393939312'::uuid, 'edit')),
    ('l3_later_link', create_grant_link('93939393-9393-9393-9393-939393939312'::uuid, 'view'));
select update_entry('93939393-9393-9393-9393-939393939321'::uuid, 'Elsewhere', null, '{}'::uuid[], '[]'::jsonb,
    '[{"id":"93939393-9393-9393-9393-939393939331","field_id":null,"position":0}]'::jsonb);

reset role;
insert into remembered
select 'l1_token', token from share_link where list_id = '93939393-9393-9393-9393-939393939310'
union all
select 'l3_token', token from share_link where list_id = '93939393-9393-9393-9393-939393939312';
set role authenticated;

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'l3_edit_link'));

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939302","role":"authenticated"}';
select claim_grant_link((select value from remembered where key = 'l1_edit_link'));
select claim_grant_link((select value from remembered where key = 'l2_edit_link'));

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939303","role":"authenticated"}';
select watch_share_link((select value from remembered where key = 'l1_token'));

-- ---------------------------------------------------------------------------------------------
-- A Report, in the app: anyone who can see the List, about it or one of its Entries
-- ---------------------------------------------------------------------------------------------

select lives_ok(
    $$ insert into remembered values ('watcher_report', submit_report(
        '93939393-9393-9393-9393-939393939310'::uuid, '93939393-9393-9393-9393-939393939320'::uuid,
        'harassment', 'Names a real person and insults them.')) $$,
    'a Share Link Watcher can report an Entry they can see'
);

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939302","role":"authenticated"}';
select lives_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939311'::uuid, null, 'other', 'The whole List is spam.') $$,
    'a grant-holder can report a Private List they hold a grant on'
);

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select lives_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939310'::uuid, '93939393-9393-9393-9393-939393939320'::uuid, 'illegal', 'A grant-holder added this.') $$,
    'an owner can report an Entry in their own List'
);

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939304","role":"authenticated"}';
select throws_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939311'::uuid, null, 'other', 'Probing.') $$,
    'CT002',
    'no List 93939393-9393-9393-9393-939393939311 for this Account',
    'a stranger cannot report a List they cannot see, and learns nothing about whether it exists'
);

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939303","role":"authenticated"}';
select throws_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939310'::uuid, '93939393-9393-9393-9393-939393939321'::uuid, 'other', 'Wrong List.') $$,
    'CT005',
    'no Entry 93939393-9393-9393-9393-939393939321 for this Account',
    'an Entry is reported only through the List that holds it'
);

select throws_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939310'::uuid, null, 'other', '   ') $$,
    'CT014',
    'a Report needs an account of the problem',
    'a Report carries the reporter''s account of the problem'
);

-- ---------------------------------------------------------------------------------------------
-- A Report through a Share Link, with no Account: the Worker sends it, as service_role, with the
-- visitor's IP (#113)
-- ---------------------------------------------------------------------------------------------

set role service_role;
set request.jwt.claims to '{"role":"service_role"}';

select lives_ok(
    $$ insert into remembered values ('anon_report', submit_web_share_link_report(
        (select value from remembered where key = 'l1_token'), '93939393-9393-9393-9393-939393939320'::uuid,
        'sexual_content', 'Explicit photo.', '203.0.113.93')) $$,
    'a visitor with no Account can report an Entry through the Share Link'
);

select lives_ok(
    $$ select submit_web_share_link_report((select value from remembered where key = 'l1_token'), null, 'violence_or_hate', 'The List itself.', '203.0.113.93') $$,
    'and the List as a whole'
);

select throws_ok(
    $$ select submit_web_share_link_report('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', null, 'other', 'Guess.', '203.0.113.93') $$,
    'CT010',
    'no such link',
    'a token that reaches no List reports nothing'
);

select throws_ok(
    $$ select submit_web_share_link_report((select value from remembered where key = 'l1_token'), '93939393-9393-9393-9393-939393939321'::uuid, 'other', 'Not in this List.', '203.0.113.93') $$,
    'CT010',
    'no such link',
    'a Share Link reaches only its own List''s Entries'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';

select throws_ok(
    $$ select submit_report('93939393-9393-9393-9393-939393939310'::uuid, null, 'other', 'Anonymous in-app.') $$,
    '42501',
    null,
    'the in-app path needs an Account'
);

-- The confirmation asks for an email, once.
select lives_ok(
    $$ select add_report_email((select value from remembered where key = 'anon_report')::uuid, 'reporter@example.com') $$,
    'the reporter can leave an email address on their Report'
);

select throws_ok(
    $$ select add_report_email((select value from remembered where key = 'anon_report')::uuid, 'someone-else@example.com') $$,
    'CT010',
    'no such link',
    'a Report''s email cannot be replaced once given'
);

select throws_ok(
    $$ select add_report_email((select value from remembered where key = 'watcher_report')::uuid, 'not an email') $$,
    'CT014',
    'that is not an email address',
    'an email address has to look like one'
);

-- Nobody reads a Report through the API -- not its subject, not its reporter, not a visitor.
select throws_ok($$ select count(*) from report $$, '42501', null, 'a visitor cannot read Reports');

set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select throws_ok($$ select count(*) from report $$, '42501', null, 'the Account a Report concerns cannot read it');

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939303","role":"authenticated"}';
select throws_ok($$ select count(*) from report $$, '42501', null, 'the reporter cannot read Reports either');

reset role;
reset request.jwt.claims;

select results_eq(
    $$ select category::text, entry_id, subject_account_id, reporter_account_id, share_link_token is not null, reporter_email
       from report where id = (select value from remembered where key = 'anon_report')::uuid $$,
    $$ values ('sexual_content', '93939393-9393-9393-9393-939393939320'::uuid, '93939393-9393-9393-9393-939393939301'::uuid,
               null::uuid, true, 'reporter@example.com') $$,
    'a Share Link Report records its Entry, its subject, the token it came through and no reporting Account'
);

select is(
    (select reporter_account_id from report where id = (select value from remembered where key = 'watcher_report')::uuid),
    '93939393-9393-9393-9393-939393939303'::uuid,
    'an in-app Report records who sent it'
);

-- Reports alone never change anything: the ladder never auto-escalates.
select is(
    (select visibility::text from list where id = '93939393-9393-9393-9393-939393939310'),
    'public',
    'a reported List stays as it was until an operator acts'
);

select is((select count(*)::int from quarantine), 0, 'no Report Quarantines anyone by itself');

-- ---------------------------------------------------------------------------------------------
-- The operator's actions are the operator's alone
-- ---------------------------------------------------------------------------------------------

set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939305","role":"authenticated"}';
select throws_ok(
    $$ select quarantine_account('93939393-9393-9393-9393-939393939301'::uuid, 'harassment') $$,
    '42501', null, 'an Account cannot Quarantine another'
);
select throws_ok(
    $$ select hold_list_private('93939393-9393-9393-9393-939393939310'::uuid, 'harassment') $$,
    '42501', null, 'an Account cannot hold another''s List Private'
);
select throws_ok($$ select count(*) from quarantine $$, '42501', null, 'nor read who is Quarantined');

-- ---------------------------------------------------------------------------------------------
-- Quarantine
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;
select quarantine_account('93939393-9393-9393-9393-939393939301'::uuid, 'harassment');

select is(
    (select visibility::text from list where id = '93939393-9393-9393-9393-939393939310'),
    'private',
    'every Public List of a Quarantined Account flips to Private'
);
select is(
    (select count(*)::int from share_link where list_id = '93939393-9393-9393-9393-939393939310'),
    0,
    'which ends its Share Link'
);
select is(
    (select visibility::text from list where id = '93939393-9393-9393-9393-939393939312'),
    'public',
    'a List the Account only holds a grant on keeps its Visibility'
);

set role anon;
set request.jwt.claims to '{"role":"anon"}';
select throws_ok(
    $$ select open_share_link((select value from remembered where key = 'l1_token')) $$,
    'CT010', 'no such link',
    'the old Share Link answers as any dead link does'
);
select throws_ok(
    $$ select open_grant_link((select value from remembered where key = 'l2_unclaimed_link')) $$,
    'CT010', 'no such link',
    'an unclaimed grant-link on its Lists opens nothing'
);
select throws_ok(
    $$ select load_profile('quarantinecandidate') $$,
    'CT010', 'no such link',
    'its Profile, with no Public List left, reads as any dead link does'
);

-- What the Quarantined Account can still do: read what it owns.
set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select is((select count(*)::int from list where account_id = auth.uid()), 2, 'a Quarantined Account still reads its Lists');
select is((select count(*)::int from entry where list_id = '93939393-9393-9393-9393-939393939310'), 1, 'and their Entries');

-- What it can't: write an Entry anywhere, change a List, Share, grant, or delete.
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '93939393-9393-9393-9393-939393939311'::uuid, 'New', null, '[]'::jsonb) $$,
    'CT012', 'this Account is in Quarantine', 'it cannot add an Entry to its own List'
);
select throws_ok(
    $$ select update_entry('93939393-9393-9393-9393-939393939320'::uuid, 'Changed', null, '{}'::uuid[], '[]'::jsonb) $$,
    'CT012', 'this Account is in Quarantine', 'nor change one'
);
select throws_ok(
    $$ select delete_entry('93939393-9393-9393-9393-939393939320'::uuid) $$,
    'CT012', 'this Account is in Quarantine', 'nor delete one'
);
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '93939393-9393-9393-9393-939393939312'::uuid, 'Elsewhere too', null, '[]'::jsonb) $$,
    'CT012', 'this Account is in Quarantine', 'nor add one to another Account''s List it holds an edit grant on'
);
select throws_ok(
    $$ update list set visibility = 'public' where id = '93939393-9393-9393-9393-939393939311' $$,
    'CT012', 'this Account is in Quarantine', 'it cannot make a List Public'
);
select throws_ok(
    $$ update list set name = 'Renamed' where id = '93939393-9393-9393-9393-939393939311' $$,
    'CT012', 'this Account is in Quarantine', 'nor change a List''s identity'
);
select throws_ok(
    $$ select save_schema('93939393-9393-9393-9393-939393939311'::uuid, false, false, '[]'::jsonb) $$,
    'CT012', 'this Account is in Quarantine', 'nor its Schema'
);
select throws_ok(
    $$ select create_list(gen_random_uuid(), 'Another', '', null, 'private', true, false, '[]'::jsonb) $$,
    'CT012', 'this Account is in Quarantine', 'nor create a List'
);
select throws_ok(
    $$ select create_grant_link('93939393-9393-9393-9393-939393939311'::uuid, 'view') $$,
    'CT012', 'this Account is in Quarantine', 'nor grant Permission'
);
select throws_ok(
    $$ select delete_list('93939393-9393-9393-9393-939393939311'::uuid) $$,
    'CT012', 'this Account is in Quarantine', 'nor delete a List an operator may still need'
);

select ok(
    not can_write_photo('93939393-9393-9393-9393-939393939330'),
    'nor overwrite a Photo''s bytes in its own List'
);
select ok(
    not can_write_photo('93939393-9393-9393-9393-939393939331'),
    'nor in another Account''s List it holds an edit grant on'
);
select ok(
    can_view_photo('93939393-9393-9393-9393-939393939330'),
    'though it still sees its own Photos'
);
-- Being granted isn't granting: it may still claim a link someone else made for it.
select lives_ok(
    $$ select claim_grant_link((select value from remembered where key = 'l3_later_link')) $$,
    'a Quarantined Account can still claim a grant-link to another Account''s List'
);

select is(
    load_moderation_notices(),
    '{"quarantine": {"category": "harassment"}, "held_lists": [], "profile_hold": null, "removal": null}'::jsonb,
    'the Quarantined Account is told the category, never the Report'
);

-- Others lose what they held on its Lists.
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939302","role":"authenticated"}';
select is(
    (select count(*)::int from list where id in ('93939393-9393-9393-9393-939393939310', '93939393-9393-9393-9393-939393939311')),
    0,
    'a grant-holder no longer sees a Quarantined Account''s Lists'
);
select is(
    (select count(*)::int from entry where list_id = '93939393-9393-9393-9393-939393939310'),
    0,
    'nor their Entries'
);
select throws_ok(
    $$ select save_entry(gen_random_uuid(), '93939393-9393-9393-9393-939393939311'::uuid, 'Sneaked', null, '[]'::jsonb) $$,
    '42501', null, 'nor writes to them, edit grant or not'
);
select is(
    (select jsonb_agg(w -> 'details') from jsonb_array_elements(load_watched_lists()) w),
    '[null, null]'::jsonb,
    'both are dead tiles, identical to any other loss of access'
);
select is(load_moderation_notices(), '{"quarantine": null, "held_lists": [], "profile_hold": null, "removal": null}'::jsonb, 'and nothing tells them why');

-- ---------------------------------------------------------------------------------------------
-- Lifting Quarantine
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;
select lift_quarantine('93939393-9393-9393-9393-939393939301'::uuid);

set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939302","role":"authenticated"}';
select is(
    (select count(*)::int from list where id = '93939393-9393-9393-9393-939393939311'),
    1,
    'lifting Quarantine brings named grants back'
);

set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939301","role":"authenticated"}';
select lives_ok(
    $$ select save_entry(gen_random_uuid(), '93939393-9393-9393-9393-939393939311'::uuid, 'Back', null, '[]'::jsonb) $$,
    'and the Account can write again'
);

-- ---------------------------------------------------------------------------------------------
-- Holding one Public List Private
-- ---------------------------------------------------------------------------------------------

reset role;
reset request.jwt.claims;
select throws_ok(
    $$ select hold_list_private('93939393-9393-9393-9393-939393939314'::uuid, 'other') $$,
    'CT009', 'List 93939393-9393-9393-9393-939393939314 is Private and has no Share Link',
    'an already-Private List has nothing for the hold to sever'
);
select hold_list_private('93939393-9393-9393-9393-939393939313'::uuid, 'sexual_content');

select is(
    (select visibility::text from list where id = '93939393-9393-9393-9393-939393939313'),
    'private',
    'a held List is forced Private'
);
select is(
    (select visibility::text from list where id = '93939393-9393-9393-9393-939393939312'),
    'public',
    'the owner''s other Public Lists are untouched'
);

set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939305","role":"authenticated"}';
select throws_ok(
    $$ update list set visibility = 'public' where id = '93939393-9393-9393-9393-939393939313' $$,
    'CT013', 'List 93939393-9393-9393-9393-939393939313 is held Private',
    'its owner cannot make it Public again while it is held'
);
select lives_ok(
    $$ select save_entry(gen_random_uuid(), '93939393-9393-9393-9393-939393939313'::uuid, 'Still mine', null, '[]'::jsonb) $$,
    'but keeps using it otherwise'
);
select is(
    load_moderation_notices(),
    '{"quarantine": null, "held_lists": [{"list_id": "93939393-9393-9393-9393-939393939313", "category": "sexual_content"}], "profile_hold": null, "removal": null}'::jsonb,
    'the owner is told which List, and the category'
);

reset role;
reset request.jwt.claims;
select lift_list_hold('93939393-9393-9393-9393-939393939313'::uuid);

set role authenticated;
set request.jwt.claims to '{"sub":"93939393-9393-9393-9393-939393939305","role":"authenticated"}';
select lives_ok(
    $$ update list set visibility = 'public' where id = '93939393-9393-9393-9393-939393939313' $$,
    'once the hold is lifted, the owner may make it Public again'
);

select * from finish();
rollback;
