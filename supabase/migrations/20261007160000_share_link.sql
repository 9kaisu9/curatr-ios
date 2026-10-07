-- #87: a List's Share Link token. Per ADR-0004 Visibility has two states, and a Public List always
-- has a permanent Share Link while a Private one never does -- so the token isn't something a
-- client asks for, it's a consequence of `list.visibility`. A trigger on that column is what keeps
-- the two coupled: whatever path changes Visibility (today `saveListDetails`'s plain update, later
-- Quarantine's forced flip to Private), the token follows without that path having to remember.
--
-- A table of its own rather than a column on `list`: `list` is readable by its owner through
-- PostgREST and will become readable by grant-holders and Watchers once #88 lands, none of whom may
-- learn the token just by reading the List. Here it sits behind owner-only RLS, and the Share Link
-- page (#89) will resolve it server-side.
--
-- No client write policy at all, not even for the owner: an owner-chosen token would be a
-- guessable one, and a direct delete would leave a Public List with no Share Link. The only two
-- ways a token changes are Visibility and `regenerate_share_link`, both security definer.

create table share_link (
    list_id uuid primary key references list (id) on delete cascade,
    token text not null unique,
    -- When this token was issued: regenerating replaces it, so this moves with it.
    issued_at timestamptz not null default now()
);

alter table share_link enable row level security;

-- Resolving a token anonymously is the Share Link page's job, through its own server-side path --
-- never a PostgREST read -- so `anon` gets no access to the table at all.
revoke all on share_link from anon;

create policy share_link_select_own on share_link
    for select
    using (owns_list(list_id));

-- 24 random bytes, base64url-encoded: 32 characters with no padding, safe in a URL path as-is.
-- 192 bits is far past guessable, and the token -- never the List id -- is what the link carries.
create or replace function new_share_link_token()
returns text
language sql
volatile
set search_path = public, extensions
as $$
    select translate(encode(gen_random_bytes(24), 'base64'), '+/', '-_');
$$;

revoke execute on function new_share_link_token() from public, anon, authenticated;

-- Fires on every write that names `visibility`, including the edit-List save that rewrites it
-- unchanged, so it acts only on a real change -- otherwise every save of a Public List would
-- silently revoke its link. Security definer because the invoking owner has no write policy here.
create or replace function sync_share_link()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if tg_op = 'UPDATE' and old.visibility is not distinct from new.visibility then
        return null;
    end if;

    if new.visibility = 'public' then
        insert into share_link (list_id, token)
        values (new.id, new_share_link_token())
        on conflict (list_id) do nothing;
    else
        delete from share_link where list_id = new.id;
    end if;

    return null;
end;
$$;

revoke execute on function sync_share_link() from public, anon, authenticated;

create trigger list_sync_share_link
    after insert or update of visibility on list
    for each row
    execute function sync_share_link();

-- Lists that were already Public before this migration get their token now, so none is left
-- Public without one.
insert into share_link (list_id, token)
select id, new_share_link_token()
from list
where visibility = 'public'
on conflict (list_id) do nothing;

-- The owner's one way to revoke a Share Link: replace the token, which cuts off everyone holding
-- the old one at once (CONTEXT.md's Share Link entry). Returns the new token.
--
-- 'CT002' for a List that isn't the caller's, worded and coded exactly as `save_schema`'s, so a
-- probe can't tell someone else's List from a missing one. 'CT009' for the caller's own Private
-- List, which has no Share Link to regenerate -- going Public is what creates one.
create or replace function regenerate_share_link(p_list_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
    new_token text;
begin
    if not owns_list(p_list_id) then
        raise exception 'no List % for this Account', p_list_id using errcode = 'CT002';
    end if;

    update share_link
    set token = new_share_link_token(),
        issued_at = now()
    where list_id = p_list_id
    returning token into new_token;

    if new_token is null then
        raise exception 'List % is Private and has no Share Link', p_list_id using errcode = 'CT009';
    end if;

    return new_token;
end;
$$;

revoke execute on function regenerate_share_link(uuid) from public, anon;
grant execute on function regenerate_share_link(uuid) to authenticated;
