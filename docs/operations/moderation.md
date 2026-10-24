# Moderation: dealing with a Report

There is no admin UI in v1 (#24). The `report` table is the queue, and the Supabase SQL editor,
signed in as `postgres`, is where every action is taken. Nothing escalates by itself, and nothing
here ever deletes: Account Deletion is the Account's own act, never a remedy.

## Reading the queue

```sql
select id, created_at, category, details, list_id, entry_id, subject_account_id,
       share_link_token is not null as via_share_link, reporter_account_id, reporter_email
from report
where resolved_at is null
order by category = 'intimate_image' desc, category in ('sexual_content', 'illegal') desc, created_at;
```

A Report sent from the web with no Account also carries `reporter_ip` (#113), for spotting one
sender behind many Reports. It's cleared 30 days after the Report arrives, as the privacy policy
promises, and is never shown to anyone the Report concerns. Web Reports are limited to 5 an hour per
IP and 50 a day per Share Link or Handle (`app_config`). Anything over those limits is dropped
before it reaches this queue.

A Report with no `list_id` is about a Profile itself (#94): its display name, Handle, picture or
bio, as `/@handle` shows them. `subject_account_id` is the Account the Profile belongs to:

```sql
select handle, display_name, bio from profile where account_id = '<subject account id>';
```

*Intimate image* Reports come first: check the queue daily. *Sexual content* and *illegal* are same-day; everything else within a few days. Act on a credible
Report first, then investigate: every remedy below is reversible.

"This Account keeps getting reported":

```sql
select subject_account_id, count(*) from report group by 1 order by 2 desc;
```

## The ladder, lowest rung first

1. **One Entry.** The List's owner can delete it themselves. Ask them to, or move up a rung if they
   don't.
2. **One Public List** — hold it Private. Its Share Link ends, it leaves the Profile, and its owner
   can't make it Public again until the hold is lifted. They're shown the category and
   support@getcuratr.app on the List. An already-Private List has no link to sever, so this refuses it:
   use Quarantine.

   ```sql
   select hold_list_private('<list id>', '<category>', '<report id>');
   select lift_list_hold('<list id>');   -- the owner may then make it Public again
   ```

3. **The Account** — Quarantine. Every Public List it owns goes Private. Grants others hold on its
   Lists stop working, and its Profile shows no Lists. It can still read its own Lists but can't
   change, share or delete anything. It's shown the category and support@getcuratr.app. Entries it
   added to other people's Lists are untouched; remove one of those with rung 1.

   ```sql
   select quarantine_account('<account id>', '<category>', '<report id>');
   select lift_quarantine('<account id>');   -- grants work again; its Lists stay Private
   ```

   A Quarantined Account can't edit its Profile either.

## Intimate image Reports

An intimate image Report (UK Online Safety Act s.20A) is about one Entry. It carries `subject_role`
(the person shown, or someone acting for them), `declared_at`, and a required `reporter_email`.
It holds the Entry on arrival, so the content is already down for everyone but its owner, which
meets the Act's 48 hours (s.10(3A)). One from a reporter over the hourly limit holds nothing:

```sql
select r.id, r.entry_id, r.created_at, h.entry_id is not null as held
from report r left join entry_hold h on h.entry_id = r.entry_id
where r.category = 'intimate_image' and r.resolved_at is null;

select hold_entry('<entry id>', '<report id>');   -- if it isn't held yet: do this within 48 hours
```

Then decide, and write to the reporter either way:

- **It is what it says.** Keep the hold: that's the takedown. Check the same Account's other Lists
  for the same or substantially the same image, and hold those Entries too (s.10(3A)). Quarantine or
  Remove the Account if it fits.
- **It isn't intimate image content, or the reporter isn't the person shown or acting for them**
  (s.10(3B)). Lift the hold. The Entry is seen again exactly as before.

  ```sql
  select lift_entry_hold('<entry id>');
  ```

`hold_entry` also works by hand, for any Entry, without an intimate image Report.

## Complaints and appeals

Anything that isn't a Report on a piece of content goes to support@getcuratr.app: a complaint about
how a Report was handled, or an appeal against a remedy (OSA s.21). Every moderation banner, every
web page's footer and every Report confirmation says so. Kai decides each one. Acknowledge within a
few days, decide promptly, and reverse the remedy if the appeal succeeds, as far as possible. A
removed Photo can't be restored (ADR-0006).

## Reports dropped without a word

The ICU D13 written policy belongs here, reviewed yearly. Ordinary web Reports over the rate limits,
and ones from a form the visitor never fetched, are dropped while the sender is told they arrived.
Intimate image Reports never are: over the limit they're recorded without a hold, and from an
unfetched form the visitor is asked to send it again.

## A Profile's own content

The ladder above never changes a Profile's name, Handle, picture or bio. Quarantine empties the
Profile of Lists, but the page stays up, still showing its name, Handle, picture and bio, so it
gives nothing away. When a Report on the Profile itself is upheld, hold the Profile instead, or as
well. This clears its display name, bio and picture (the picture's bytes go at once), and its
Account can't edit them until the hold is lifted. It's shown the category and support@getcuratr.app on
its Profile. Its Lists are untouched.

For an offensive Handle, pass `true` last. The Account gets a random `user_…` Handle. The old
`/@handle` becomes a dead link and is retired: no Account is ever given it again. This is the one
way a Handle ever changes.

```sql
select hold_profile('<account id>', '<category>', '<report id>');         -- name, bio, picture
select hold_profile('<account id>', '<category>', '<report id>', true);   -- and the Handle
select lift_profile_hold('<account id>');   -- it may edit again; nothing cleared comes back
```

Categories: `sexual_content`, `violence_or_hate`, `harassment`, `illegal`, `other`.

## Closing a Report

If the reporter left an email (`reporter_email`), send them one templated line with the outcome
and how to ask for a review (DSA Article 16). Then:

```sql
update report set resolved_at = now() where id = '<report id>';
```

Retention (privacy policy): resolved Reports are deleted after 12 months.

## Copyright

A copyright claim isn't a Report. It reaches support@getcuratr.app as a § 512(c)(3) notice through the
designated agent details on `/copyright` and in the Terms of Use, §7.
