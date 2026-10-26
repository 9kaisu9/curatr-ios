-- A List's card and font colours, picked as any hex colour under its Name. They ride in `list.icon`
-- beside its image, so every RPC that already carries `icon` carries them too: `icon_color` is the
-- font colour, `background_color` the card's, each "#RRGGBB" or a preset's name as older Lists
-- hold it. A List with colours but no image is the new kind "none"; with neither, `icon` stays null.
alter table list
    drop constraint list_icon_kind,
    add constraint list_icon_kind check (
        icon is null or icon ->> 'kind' in ('symbol', 'photo', 'none')
    );
