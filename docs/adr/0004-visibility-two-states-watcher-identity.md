# Visibility collapses to two states; the owner sees watcher identity

#14 gave **Visibility** three states — Private, Link-only, Public — reasoning that a creator might want a
permanent link handed out without the List appearing on their **Profile**. The same ticket decided the
owner sees only a watcher count, never identities, partly to keep Stelli's shape away from "social
network" framing ahead of the App Store age-rating questionnaire (#23).

#15, designing how a **named grant** is invited and revoked, found neither trade held up once the
invitation flow was worked through concretely, and reversed both.

## Considered options

- **Keep three Visibility states.** Nothing on the map ever used the unlisted-permanent-link case; it was
  speculative from day one. Carrying it forward means every Sharing surface (grant scope, Report ladder,
  Profile listing) has to reason about a state nobody needed.
- **Two states — Private, Public — with Public always listed (chosen).** A List either has no anonymous
  surface at all, or has both a permanent link and a Profile listing, never one without the other.
- **Keep watcher counts anonymous.** Consistent with #14, but #23 already found Guideline 1.2's
  UGC/moderation duties apply to Stelli regardless of "no discovery" framing — so anonymity here was
  buying no App Store protection it didn't already lack.
- **Owner sees watcher identity (chosen).** The list is owner-private — never shown to a third party or
  on the public Profile — so the "no discovery" surface an outside visitor sees is unchanged.

## Decision

**Visibility is Private or Public, coupled to whether a permanent Share Link exists.** A Private List has
no anonymous surface at all; the owner's only lever is a **temporary** link:

- Opened anonymously, it gives a view with no lasting record — no sign-in needed.
- Choosing to **Watch** it instead requires signing in, converting the view into a permanent named
  **view** grant (same mechanism as an edit grant — see `CONTEXT.md`'s Permission entry).

**On a Public List, the owner sees every watcher by identity, not merely a count.** There is deliberately
no way to remove one specific watcher: a Public List's whole shape is an open, permanent link, so
revoking one person's access can't stop them reopening the same link anonymously. The only real lever
remains regenerating the link, which affects everyone — adding a "Remove" affordance would promise
control the architecture can't deliver.

## Consequences

- `CONTEXT.md`'s Sharing, Share Link, Permission and Watch entries are rewritten; **Link-only** moves to
  Retired terms.
- A Private List needs no new link *type* — the grant-link already designed for edit invitations
  (single-use, requires sign-in) is reused for view invitations too. The only new behaviour is that
  *opening* it doesn't itself require sign-in; only *Watching* does.
- Refines ADR-0003: a Watch is still a live reference, never a copy — that holds unchanged. What changes
  is who Watching is visible to, and what a Private List's temporary link is used for before it becomes
  a Watch.
- #31 (extending the Report ladder to Public Lists and Profiles) is unaffected — "Public" still names the
  same audience-facing surface, just without the Link-only middle tier.
