# Watching a List is a live reference, not a copy

`CONTEXT.md` asserted from the map's first day that **Importing** a List you can view creates an independent copy under your own Account — and the prior Stelli implementation was built exactly that way, as a `list_subscriptions` row it internally called a "subscription". #14 revisited this once Profiles entered scope: a Profile is meant to work as a portfolio, where watching someone's List should keep showing their updates, and a public creator's List that a thousand people "Imported" would otherwise multiply the owner's photos a thousand times over — direct storage cost with no cap. **We reject the copy semantics. Reaching a List you don't own — via its Share Link, or because it's Public — creates a live reference, named Watch.** Nothing is duplicated; the reference disappears (as a dismissible dead tile) if the owner revokes, un-publishes, is Quarantined, or deletes the Account or List.

## Considered options

- **Independent copy (the original assumption, and what shipped once already).** Gives the watcher an editable List of their own, but multiplies storage and Media bytes per watcher, and ties nothing to the owner's later changes.
- **Live reference, named Watch (chosen).** Free to create, keeps a Profile's Lists current, and matches the collaboration case (#15) the same ticket folded in. Costs the watcher independence: their view can vanish for reasons outside their control.

## Consequences

- **#21's "what does Importing copy" question dissolves.** There is nothing to copy, so Media, Schema and cost questions raised there for the copy case no longer apply to Watch.
- **A true copy is still a plausible future feature**, reserved under the name **Copy**, not Import — see `CONTEXT.md`'s Retired terms.
- **Access-loss now needs a UX answer it didn't need before**: a dead tile the watcher dismisses themselves, with identical wording regardless of cause, so an Account's Quarantine status is never disclosed to its watchers.
- **Refined by ADR-0004**: Watching a Public List is now identified to its owner, not anonymous; a Private List's path to Watching goes through a temporary, initially-anonymous link. The reference-not-copy semantics here are untouched.
