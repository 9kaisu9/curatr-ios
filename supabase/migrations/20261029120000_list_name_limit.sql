-- A List's Name is required, trimmed, and at most 40 characters, counted as `char_length` counts
-- them — what the app already saves: it trims the Name, won't save it blank, and stops typing at
-- the same count (`ListDetails.nameLimit`). The column's '' default predates Names being required
-- and is dropped with it.
alter table list
    alter column name drop default,
    add constraint list_name_length check (name = btrim(name) and char_length(name) between 1 and 40);
