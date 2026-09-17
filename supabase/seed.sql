-- Local/test-only seed data. Stands in for a real SchemaRepository conformance (#38),
-- which doesn't exist yet -- mirrors AddEntryFixtures.swift's schema so later tickets
-- (starting with #65) have a fixed List/Schema to test the Entry-writing path against.

-- Two test accounts: the owning account, and a second account used to exercise RLS's
-- "a differently-owned write is rejected" behavior.
insert into auth.users (instance_id, id, aud, role, email)
values
    ('00000000-0000-0000-0000-000000000000', '11111111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'owner@example.com'),
    ('00000000-0000-0000-0000-000000000000', '22222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'other@example.com');

insert into list (id, account_id)
values ('33333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111');

-- Cuisine (Single-Select)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'single_select');

insert into field_option (id, field_id)
values
    ('a0000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-000000000001'),
    ('a0000000-0000-0000-0000-0000000000a2', 'a0000000-0000-0000-0000-000000000001'),
    ('a0000000-0000-0000-0000-0000000000a3', 'a0000000-0000-0000-0000-000000000001');

-- Price Level (Number, bounds 1-4)
insert into field (id, list_id, type, lower_bound, upper_bound)
values ('a0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333', 'number', 1, 4);

-- Visited On (Date)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'date');

-- Would Return (Boolean)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000004', '33333333-3333-3333-3333-333333333333', 'boolean');

-- Dietary Tags (Multi-Select)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000005', '33333333-3333-3333-3333-333333333333', 'multi_select');

insert into field_option (id, field_id)
values
    ('a0000000-0000-0000-0000-0000000005a1', 'a0000000-0000-0000-0000-000000000005'),
    ('a0000000-0000-0000-0000-0000000005a2', 'a0000000-0000-0000-0000-000000000005'),
    ('a0000000-0000-0000-0000-0000000005a3', 'a0000000-0000-0000-0000-000000000005');

-- Notes (Text)
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000006', '33333333-3333-3333-3333-333333333333', 'text');

-- Menu Photos (Photo) -- no field_value row is ever written for this Field per #65's scope.
insert into field (id, list_id, type)
values ('a0000000-0000-0000-0000-000000000007', '33333333-3333-3333-3333-333333333333', 'photo');
