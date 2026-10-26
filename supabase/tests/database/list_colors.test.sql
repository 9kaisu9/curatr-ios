-- SQL-level tests for a List's card and font colours in `list.icon`, including a List with
-- colours but no image. Run with `supabase test db`.
begin;
create extension if not exists pgtap;

select plan(3);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '99999999-9999-9999-9999-999999999901', 'authenticated', 'authenticated', 'owner@colors.test');

set role authenticated;
set request.jwt.claims to '{"sub":"99999999-9999-9999-9999-999999999901","role":"authenticated"}';

select lives_ok(
    $$ select create_list(
        '99999999-9999-9999-9999-999999999910'::uuid, 'Wine', '',
        '{"kind":"none","icon_color":"#F2E8CF","background_color":"#3A1F5D"}'::jsonb,
        'private', true, false, '[]'::jsonb
    ) $$,
    'create_list saves a List with colours and no image'
);

select is(
    (select icon from list where id = '99999999-9999-9999-9999-999999999910'),
    '{"kind":"none","icon_color":"#F2E8CF","background_color":"#3A1F5D"}'::jsonb,
    'its colours are stored as given'
);

select throws_ok(
    $$ update list set icon = '{"kind":"hologram"}'::jsonb
       where id = '99999999-9999-9999-9999-999999999910' $$,
    '23514',
    null,
    'an unknown icon kind is still refused'
);

select * from finish();
rollback;
