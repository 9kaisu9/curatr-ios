-- SQL-level test suite for #244: a List's Writing Style. It starts on Just the facts, can be chosen
-- when creating a List, only the owner may change it, and an edit grant-holder can read it, since
-- their Voice Entries follow it. Run with `supabase test db`. Fixtures are self-contained, per #63's
-- precedent.
begin;
create extension if not exists pgtap;

select plan(9);

insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '24424424-2442-4424-4244-244244244401', 'authenticated', 'authenticated', 'owner@test.local'),
    ('00000000-0000-0000-0000-000000000000', '24424424-2442-4424-4244-244244244402', 'authenticated', 'authenticated', 'editor@test.local');

set role authenticated;
set request.jwt.claims to '{"sub":"24424424-2442-4424-4244-244244244401","role":"authenticated"}';

-- Creating a List

select create_list(
    '24424424-2442-4424-4244-244244244410', 'From an older build', '', null, 'private', true, false, '[]'::jsonb
);
select create_list(
    '24424424-2442-4424-4244-244244244411', 'Journal', '', null, 'private', true, false, '[]'::jsonb,
    p_writing_style => 'written_up'
);

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244410'),
    'just_the_facts',
    'a List created without saying is on Just the facts, as an older app build creates one'
);

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244411'),
    'written_up',
    'create_list keeps the Writing Style it was given'
);

select throws_ok(
    $$select create_list(
        '24424424-2442-4424-4244-244244244412', 'Bad', '', null, 'private', true, false, '[]'::jsonb,
        p_writing_style => 'food_critic'
    )$$,
    '22P02',
    null,
    'create_list refuses a Writing Style that does not exist'
);

-- Changing it

update list set writing_style = 'written_up' where id = '24424424-2442-4424-4244-244244244410';

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244410'),
    'written_up',
    'the owner can change it'
);

update list set writing_style = 'just_the_facts' where id = '24424424-2442-4424-4244-244244244411';

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244411'),
    'just_the_facts',
    'and change it back'
);

select throws_ok(
    $$update list set writing_style = 'food_critic' where id = '24424424-2442-4424-4244-244244244411'$$,
    '22P02',
    null,
    'the column refuses a Writing Style that does not exist'
);

-- An edit grant-holder

reset role;
insert into list_grant (list_id, account_id, permission)
values ('24424424-2442-4424-4244-244244244410', '24424424-2442-4424-4244-244244244402', 'edit');

set role authenticated;
set request.jwt.claims to '{"sub":"24424424-2442-4424-4244-244244244402","role":"authenticated"}';

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244410'),
    'written_up',
    'an edit grant-holder can read it, since their Voice Entries follow it'
);

select is_empty(
    $$update list set writing_style = 'just_the_facts'
      where id = '24424424-2442-4424-4244-244244244410'
      returning id$$,
    'an edit grant-holder calling the backend changes nothing'
);

set role authenticated;
set request.jwt.claims to '{"sub":"24424424-2442-4424-4244-244244244401","role":"authenticated"}';

select is(
    (select writing_style::text from list where id = '24424424-2442-4424-4244-244244244410'),
    'written_up',
    'so it stays as the owner set it'
);

select * from finish();
rollback;
