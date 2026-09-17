-- ADR-0001's fixed value-table layout: list, field, field_option, entry, field_value, media.
-- This migration ships entry/field_value in full, plus only the list/field/field_option
-- columns #63 needs as foreign-key targets and for field_value validation. The rest of
-- list/field/field_option (name, position, retired, ...) lands with #38's real
-- SchemaRepository conformance, which owns designing that write path.

create table list (
    id uuid primary key default gen_random_uuid(),
    account_id uuid not null references auth.users (id) on delete cascade,
    created_at timestamptz not null default now()
);

create index list_account_id_idx on list (account_id);

create type field_type as enum (
    'text',
    'number',
    'date',
    'boolean',
    'single_select',
    'multi_select',
    'photo'
);

create table field (
    id uuid primary key default gen_random_uuid(),
    list_id uuid not null references list (id) on delete cascade,
    type field_type not null,
    lower_bound numeric,
    upper_bound numeric,
    created_at timestamptz not null default now()
);

create index field_list_id_idx on field (list_id);

create table field_option (
    id uuid primary key default gen_random_uuid(),
    field_id uuid not null references field (id) on delete cascade,
    created_at timestamptz not null default now()
);

create index field_option_field_id_idx on field_option (field_id);

-- Client-generated PK (EntryDraft.id, minted on-device) so a repeated save request after
-- a lost reply is safe to retry -- no default, the client always supplies it.
create table entry (
    id uuid primary key,
    list_id uuid not null references list (id) on delete cascade,
    name text not null,
    rating numeric(3, 1),
    deleted_at timestamptz,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index entry_list_id_idx on entry (list_id) where deleted_at is null;

-- One row per (Entry, Field) for single-valued Field Types, one row per
-- (Entry, Field, Option) for Multi-Select. Per ADR-0001, that shape (and a Single-Select
-- never holding more than one row) lives in the write path, not a database constraint --
-- accepted knowingly there, since the only writer is our own client.
create table field_value (
    id uuid primary key default gen_random_uuid(),
    entry_id uuid not null references entry (id) on delete cascade,
    field_id uuid not null references field (id) on delete cascade,
    field_option_id uuid references field_option (id) on delete cascade,
    text_value text,
    number_value numeric,
    date_value date,
    boolean_value boolean,
    created_at timestamptz not null default now()
);

create index field_value_entry_id_idx on field_value (entry_id);
create index field_value_field_id_idx on field_value (field_id);
