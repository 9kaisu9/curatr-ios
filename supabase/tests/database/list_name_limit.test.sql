-- SQL-level tests for a List's Name being required, trimmed and at most 40 characters. Run with `supabase test db`.
begin;
create extension if not exists pgtap;

select plan(5);

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '98989898-9898-9898-9898-989898989801', 'authenticated', 'authenticated', 'owner@name-limit.test');

insert into list (id, account_id, name)
values ('98989898-9898-9898-9898-989898989810', '98989898-9898-9898-9898-989898989801', 'Döner');

select lives_ok(
    $$ update list set name = repeat('ö', 40) where id = '98989898-9898-9898-9898-989898989810' $$,
    'a Name of exactly 40 characters is kept'
);

select throws_ok(
    $$ update list set name = repeat('a', 41) where id = '98989898-9898-9898-9898-989898989810' $$,
    '23514',
    null,
    'a Name of 41 characters is refused on rename'
);

select throws_ok(
    $$ insert into list (id, account_id, name)
       values ('98989898-9898-9898-9898-989898989811', '98989898-9898-9898-9898-989898989801', repeat('a', 41)) $$,
    '23514',
    null,
    'a Name of 41 characters is refused on create'
);

select throws_ok(
    $$ update list set name = '' where id = '98989898-9898-9898-9898-989898989810' $$,
    '23514',
    null,
    'a blank Name is refused'
);

select throws_ok(
    $$ update list set name = ' Döner ' where id = '98989898-9898-9898-9898-989898989810' $$,
    '23514',
    null,
    'an untrimmed Name is refused'
);

select * from finish();
rollback;
