-- SQL-level test suite for #245's Describe a List: a day's List Proposals per Account, limited by
-- `app_config.list_proposal_daily_limit`; a ledger that holds who and when, never what was
-- described, locked to service_role; and one consent covering Voice Entry and List Proposals, told
-- apart from an acceptance of the older, Voice Entry-only wording. Run with `supabase test db`.
begin;
create extension if not exists pgtap;

select plan(17);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '24524524-5245-2452-4524-524524524501', 'authenticated', 'authenticated', 'describer@proposal.test'),
    ('00000000-0000-0000-0000-000000000000', '24524524-5245-2452-4524-524524524502', 'authenticated', 'authenticated', 'other@proposal.test');

select is((select list_proposal_daily_limit from app_config), 10, 'the daily limit starts at 10');

select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524501')),
    10,
    'an Account that has described nothing today has all 10 left'
);

insert into list_proposal_usage (account_id)
select '24524524-5245-2452-4524-524524524501' from generate_series(1, 10);
insert into list_proposal_usage (account_id, created_at)
values ('24524524-5245-2452-4524-524524524501', now() - interval '2 days');

select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524501')),
    0,
    'ten today leave none: the eleventh is refused'
);
select is(
    (select daily_limit from list_proposals_left('24524524-5245-2452-4524-524524524501')),
    10,
    'and the limit comes back with it, for the message'
);
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524502')),
    10,
    'another Account''s proposals don''t count'
);

update app_config set list_proposal_daily_limit = 12;
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524501')),
    2,
    'raising the limit in app_config takes effect with no release'
);

-- A spoken description counts when it's transcribed, and the proposal made from it within 15
-- minutes takes that count up rather than adding another (#245).
update app_config set list_proposal_daily_limit = 10;
select record_list_proposal_usage('24524524-5245-2452-4524-524524524502', true);
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524502')),
    9,
    'transcribing a description counts one'
);
select record_list_proposal_usage('24524524-5245-2452-4524-524524524502', false);
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524502')),
    9,
    'and proposing from it counts no second'
);
select record_list_proposal_usage('24524524-5245-2452-4524-524524524502', false);
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524502')),
    8,
    'a typed description afterwards counts its own'
);
insert into list_proposal_usage (account_id, awaiting_proposal, created_at)
values ('24524524-5245-2452-4524-524524524502', true, now() - interval '20 minutes');
select record_list_proposal_usage('24524524-5245-2452-4524-524524524502', false);
select is(
    (select remaining from list_proposals_left('24524524-5245-2452-4524-524524524502')),
    6,
    'a transcription older than 15 minutes is no longer waiting for its proposal'
);
update app_config set list_proposal_daily_limit = 12;

select columns_are(
    'list_proposal_usage',
    array['id', 'account_id', 'created_at', 'awaiting_proposal'],
    'the ledger has no column for a description or transcript'
);

set role authenticated;
set request.jwt.claims to '{"sub":"24524524-5245-2452-4524-524524524501","role":"authenticated"}';

select is_empty($$ select 1 from list_proposal_usage $$, 'an Account reads nothing from the ledger');
select throws_ok(
    $$ insert into list_proposal_usage (account_id) values ('24524524-5245-2452-4524-524524524501') $$,
    '42501', null,
    'nor writes it'
);
select throws_ok(
    $$ select list_proposals_left('24524524-5245-2452-4524-524524524501') $$,
    '42501', null,
    'nor reads the count, which only propose-list and transcribe-audio do'
);

-- Consent: an app from before Describe a List records the old wording; this one records the new.
select set_voice_entry_consent(true);
select is(
    (select covers_list_proposals from voice_entry_consent where account_id = auth.uid()),
    false,
    'an acceptance without saying which wording is the old, Voice Entry-only one'
);
select set_voice_entry_consent(true, true);
select is(
    (select covers_list_proposals from voice_entry_consent where account_id = auth.uid()),
    true,
    'accepting the new wording records that it covers List Proposals'
);
select set_voice_entry_consent(false, true);
select is(
    (select accepted from voice_entry_consent where account_id = auth.uid()),
    false,
    'and declining it is recorded as ever'
);

reset role;

select * from finish();
rollback;
