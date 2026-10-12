-- #94: a Report on an Account's Profile itself -- its Handle or display name -- with no List or
-- Entry attached (CONTEXT.md, Report). The rest of #94, a Quarantined Account's Profile staying
-- reachable and showing no Public Lists, is already `load_profile` as
-- 20261012160000_report_and_quarantine.sql defines it.
--
-- A Report on a Profile is `report` with a null `list_id`: `subject_account_id` was always who
-- answers for it, and for a Profile that's the Account itself.

alter table report alter column list_id drop not null;

-- An Entry is only ever reported through the List holding it.
alter table report add constraint report_entry_has_list check (entry_id is null or list_id is not null);

-- By anyone, Account or not: a Profile is public at `/@handle`, so the Handle is all it takes to
-- see one. 'CT010' for a Handle no Account holds, `load_profile`'s answer. A Quarantined Account's
-- Profile is reported like any other, since refusing would say it was Quarantined. Returns the
-- Report's id, which is what `add_report_email` takes.
create or replace function submit_profile_report(
    p_handle text,
    p_category report_category,
    p_details text
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    subject uuid;
    report_id uuid;
begin
    select account_id into subject from profile where handle = lower(p_handle);

    if subject is null then
        raise exception 'no such link' using errcode = 'CT010';
    end if;

    insert into report (category, details, subject_account_id, reporter_account_id)
    values (p_category, checked_report_details(p_details), subject, auth.uid())
    returning id into report_id;

    return report_id;
end;
$$;

revoke execute on function submit_profile_report(text, report_category, text) from public;
grant execute on function submit_profile_report(text, report_category, text) to anon, authenticated;
