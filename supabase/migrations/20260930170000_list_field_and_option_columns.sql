-- The half of ADR-0001's layout #63 deliberately deferred: everything about a `list`, `field` and
-- `field_option` that isn't a foreign-key target or needed for `field_value` validation. #63's
-- migration named this ticket (#82, then #38) as the owner of that write path, and this is it.
--
-- Two families of column arrive here:
--
--   * Schema (ADR-0002's territory): a Field's name/position/required/bounds, an Option's
--     name/position/retired, and both of their soft-delete tombstones. A narrowing change here
--     never touches a `field_value` row, which is why Fields soft-delete and Options retire rather
--     than disappearing -- a retained `field`/`field_option` row is what keeps an existing
--     `field_value` self-describing (ADR-0002's "versioning becomes unnecessary" consequence).
--   * List identity (explicitly NOT Schema, per ADR-0008): name, description, icon, visibility.
--     Freely overwritable, no Entry-safety story, and updated through a path of its own.
--
-- Rating sits with List identity here rather than with the Fields, because it is one switch on the
-- List itself rather than a row in any Schema table -- `SchemaDraft` carries it, so the Schema
-- write path still writes it, but it has nowhere else to live.
--
-- Every added column is `not null default ...` so this migration can be applied over the rows #63's
-- seed already created. The write path always supplies a real value for each, so a default is how a
-- pre-existing row arrives and never how a newly-created one does.

create type list_visibility as enum ('private', 'public');

alter table list
    -- Blank only for a row that predates this migration; `create_list` always supplies a name.
    add column name text not null default '',
    add column description text not null default '',
    -- The `ListIcon` enum as jsonb rather than columns, since its two cases share no fields:
    --   {"kind":"symbol","name":"fork.knife","icon_color":"black","background_color":"white"}
    --   {"kind":"photo","jpeg_base64":"..."}
    -- Photo bytes inline is a deliberate interim: `ListIcon.photo` already holds a JPEG
    -- downscaled to 400px at quality 0.8 (`UIImage.resizedListIconJPEG`), which is tens of
    -- kilobytes -- small enough to sit in a row, and it keeps this ticket off the critical path of
    -- #86's `media` table and Storage bucket. #86 owns moving it, and `icon_photo_size` below is
    -- the guard that keeps anything larger from quietly arriving in the meantime.
    add column icon jsonb,
    add column visibility list_visibility not null default 'private',
    add column rating_enabled boolean not null default true,
    add column rating_required boolean not null default false,
    add column updated_at timestamptz not null default now(),
    add constraint list_icon_kind check (
        icon is null or icon ->> 'kind' in ('symbol', 'photo')
    ),
    -- ~1 MB of base64, an order of magnitude above what a 400px icon JPEG encodes to. Not a tuning
    -- knob: it exists so an un-downscaled original can't land in a row unnoticed.
    add constraint list_icon_photo_size check (
        icon is null
        or icon ->> 'kind' <> 'photo'
        or length(icon ->> 'jpeg_base64') <= 1400000
    );

alter table field
    add column name text not null default '',
    -- The Field's place in the Schema's ordered list, mirroring `FieldDraft.position` (0-based).
    -- No unique constraint on (list_id, position): a reorder rewrites several rows in one
    -- statement, and Postgres checks a plain unique constraint per row, so an intermediate state
    -- would trip it even though the finished state is fine.
    add column position integer not null default 0,
    add column is_required boolean not null default false,
    -- Field soft-delete. Retained, not removed, so the `field_value` rows hanging off a deleted
    -- Field stay self-describing (ADR-0002). There is no in-product restore for a Field, unlike an
    -- Option -- this column is about not destroying data, not about undo.
    add column deleted_at timestamptz;

create index field_list_id_live_idx on field (list_id) where deleted_at is null;

alter table field_option
    add column name text not null default '',
    add column position integer not null default 0,
    -- Retired: gone from the picker offered to new Entries, still shown struck-through in the
    -- builder, and every Entry already holding it untouched. The reversible state, which is why it
    -- is separate from `deleted_at` below.
    add column retired boolean not null default false,
    -- Option soft-delete, for the Option that was never in use and so had nothing to protect.
    -- `save_schema` prefers this to a hard delete whenever any `field_value` still points here.
    add column deleted_at timestamptz;

create index field_option_field_id_live_idx on field_option (field_id) where deleted_at is null;
