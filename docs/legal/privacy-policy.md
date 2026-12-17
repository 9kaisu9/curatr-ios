<!--
Draft for #32 (Publish the privacy policy, terms of use, and DMCA designated agent),
part of the Curatr v1 map (#1). Sourced from decisions already closed on the map —
#5, #6, #7, #18, #20, #21, #23, #24, #27, #28, #30, #33, #34, #35 — not new legal
judgment.

Domain, support email, and DMCA agent are now filled in against #35's planned values
and self-designation as a solo operator — none of those are new decisions, just
plumbing settled elsewhere on the map. Two things still can't be filled in by drafting:
  - [DATE] — set only at actual publication.
  - [SUPPORT PHONE] — #35 found a published home address does not satisfy §5 DDG's
    "second contact channel" requirement (EuGH C-298/07, C-649/17); a dedicated German
    forwarding number is still to be provisioned, at the same go-live trigger as the
    domain purchase itself.
Per #24's own resolution: this was meant to be generator-produced (Termly/iubenda/
Termsfeed) with one hand-written clause, not drafted solo, and revisited with a lawyer
before an EU/UK launch. Kai decided on 2026-11-03 against using a lawyer (#197), so this
draft gets no outside review.
-->

# Curatr Privacy Policy

*Last updated: [DATE] · Effective from publication*

## Who we are

Curatr is operated by Kai Su, a sole trader (Einzelunternehmen) established in Germany, Joß-Fritz-Str. 2, 71034 Böblingen, Germany ("**we**", "**us**"). For anything in this policy, or to exercise any of the rights below, contact **support@getcuratr.app** or **[SUPPORT PHONE]**.

Because we're established in Germany, the GDPR applies to how we handle your data regardless of where you live.

## What we collect, and why

| Data | Why we have it | Where it lives |
|---|---|---|
| **Email address** (verified) | Your Account identity — Sign in with Apple, Google, or email/password | Supabase (our database provider) |
| **Display name and Handle** (`@handle`) | Shown on your public Profile and as author of Public Lists | Supabase |
| **Lists, Entries, Field values, Ratings** | The content you create — this is the product | Supabase |
| **Photos** | Content you attach to an Entry. Always shrunk to a single reduced size before upload — we never store or serve the original photo your camera captured | Supabase Storage, private bucket, served only via short-lived signed links |
| **Voice Entry transcripts** | The text of what you said, used once to fill in an Entry's Fields and then kept on that Entry so you (or we, if something goes wrong) can see what it was extracted from | Supabase, attached to the Entry |
| **Subscription and purchase status** | To know whether Curatr Pro is active for your Account, and so what it unlocks: owning more Lists, and Voice Entries each month | Apple (App Store), referenced on our side by an opaque token, never your card details |
| **Reports you submit or that are submitted about your content** | To act on abuse and comply with App Store and EU rules on notice-and-action | Supabase |

### What we deliberately do **not** collect

**We never collect your voice recording.** Speech-to-text runs entirely on your device. The audio is transcribed locally and thrown away immediately — it never reaches our servers, and only the resulting text is sent anywhere. **We never keep what you describe to Describe a List.** When you say or type the idea for a List so AI can propose one, that description (and the transcript of it, if you spoke) is used for that one proposal and then dropped — it isn't stored anywhere. We only count how many Lists you've described today, to apply the daily limit. There is no advertising SDK in Curatr and no ad-tracking identifier is collected.

## Third parties we share data with

We don't sell your data. We use a small number of processors to run the service:

- **Supabase** — our database, authentication, and file storage provider. Everything in the table above lives there.
- **Anthropic** — when you use Voice Entry, the *text transcript* of your recording (never the audio) is sent to Anthropic's Claude API to extract structured values for your Entry. When you use Describe a List, what you typed, or the transcript of what you said, is sent to Anthropic's Claude API to propose a List, and isn't kept afterwards. Anthropic does not use API data to train its models by default. Before your first Voice Entry or Describe a List, Curatr shows you a separate screen asking you to agree to this before anything is sent — this policy doesn't grant that consent on your behalf.
- **Apple** — handles your subscription payment. We never see or store your card details; Apple tells us only whether your subscription is active.

If you make a List **Public** or share a **Share Link**, anyone who has that link or finds your Profile can view the List's Entries, Ratings, and photos, without needing an Account. Treat Sharing as public once you turn it on.

## How long we keep things

- **Voice Entry transcripts** live on the Entry they belong to for as long as that Entry exists.
- **Describe a List descriptions** aren't kept at all: they're dropped as soon as the proposal comes back.
- **Reports**: we keep the report itself; we delete the reporter's IP address after 30 days, and we delete a resolved report entirely after 12 months.
- **Deleted photos** are removed immediately and completely — unlike most of your data, we don't keep a recoverable copy, because a Photo can be seen by other people and a promise to revoke access has to actually revoke it. Note that our storage provider's edge cache can keep serving an already-fetched image for up to about an hour after deletion — this is a technical caching delay, not us retaining the file.
- **Deleting your Account**: see below.

## Deleting your Account

You can delete your Account from inside the app. Here's exactly what happens:

- There's a **30-day grace period**. During it, your Account can't post, share, or grant access to anything, but signing back in cancels the deletion — this protects against an accidental tap.
- After 30 days, your Account, your Lists, and your Entries are permanently deleted — including any List that someone else holds a shared editing grant on. We never hand your List to someone else without your say-so; it's deleted with everything else.
- **Entries you added to other people's Lists stay put** — deleting your Account doesn't gut someone else's List. Any photos you added to those Entries are deleted, since those are yours.
- **Voice Entry transcripts are erased immediately**, not held for the 30-day window — there's no way to undo a transcript deletion the way there is for an Entry, so there's nothing gained by waiting.
- Deleting your Account **does not cancel an active App Store subscription** — you need to do that separately, in your Apple ID subscription settings. We'll tell you this plainly on the deletion screen.

## Your rights

If you're in the EU/EEA or UK, you have the right under GDPR to:

- **Access** the data we hold about you
- **Correct** it if it's wrong
- **Delete** it (see above for what deletion actually does)
- **Export** it (data portability)
- **Object to or restrict** certain processing

To exercise any of these, email **support@getcuratr.app** or call **[SUPPORT PHONE]**. We'll respond without undue delay.

## Children

Curatr is not directed at children and requires an Account (email, Apple ID, or Google Account) to use.

## Changes to this policy

If we materially change what we collect or why, we'll update this page and, where the change is significant, tell you in the app.

## Contact

**Kai Su**
Joß-Fritz-Str. 2, 71034 Böblingen, Germany
**support@getcuratr.app** · **[SUPPORT PHONE]**
