-- #112: an owner deletes one of their Lists.
--
-- Outright, not soft: Account Deletion already deletes Lists outright (ADR-0007), and a List going
-- outright is what every dependent was built to expect. `entry`, `field`, `list_grant`,
-- `grant_link` and `share_link` cascade from `list`; Options, values and Photos cascade from those;
-- `photo_purge_on_delete` and `list_icon_purge_on_delete` purge the bytes (ADR-0006); and `watch`
-- has no foreign key, so a Watcher's row survives as a dead tile carrying the List's name
-- (ADR-0003). This function only has to check the caller and delete the row.
--
-- An RPC rather than a DELETE policy on `list`, so a refusal is 'CT002' -- worded and coded as every
-- other owner-only List RPC's, a List that isn't yours indistinguishable from one that doesn't
-- exist -- rather than a silent zero-row delete. `list` keeps having no DELETE policy (see
-- 20260930170100_list_field_and_option_rls.sql), so this is the one way in.
create or replace function delete_list(p_list_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if not owns_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    delete from list where id = p_list_id;
end;
$$;

revoke execute on function delete_list(uuid) from public, anon;
grant execute on function delete_list(uuid) to authenticated;
