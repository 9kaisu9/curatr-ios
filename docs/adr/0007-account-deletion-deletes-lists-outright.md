# Account deletion deletes Lists outright, never transfers them to a grant-holder

#20 needed to decide what happens to a **List** whose owner deletes their **Account** when someone else holds a **Permission** grant on it. Two live options: delete the List outright, or auto-transfer ownership to an edit-grant-holder so the content they were relying on survives.

## Considered options

- **Auto-transfer to an edit-grant-holder.** Preserves the content, but silently makes someone the List's owner — and liable for its Entry-cap billing per ADR-0005 — without ever asking them. When more than one edit-grant-holder exists it also needs an arbitrary tie-break rule with no good answer.
- **Block deletion until the owner resolves affected Lists manually.** Rejected by the ticket itself before it reached this ADR: Apple's guideline requires in-app deletion to always be available, so making it conditional on cleaning up Lists first is not a real option.
- **Delete outright (chosen).** Simplest, and consistent with rejecting "block" — deletion always succeeds unconditionally, and every dependent (grant-holder, Share Link, watcher) loses the List exactly as they would if the owner had deleted it directly, rather than Stelli inventing a new kind of access loss.

## Decision

**Account deletion deletes every List the Account owns, regardless of who else holds a grant on it. This happens only when a 30-day grace period ends, not the instant deletion is requested.** Until then, everything continues to work as before — grant-holders keep their access, Share Links keep resolving — because Account Deletion is still reversible by the Account itself up to that point. Once the window closes, grant-holders and Share Link visitors lose the List exactly as they would if the owner had deleted it directly.

The 30-day window deliberately reuses #7's Entry-purge cadence rather than inventing a second retention number, and gives the Account the same inert posture **Quarantine** imposes on a bad actor — unable to write, Share, or grant Permission — but, unlike Quarantine, reversible by the Account's own choice rather than only by the operator.

Voice Entry transcripts are the one thing not held for the 30 days: they are erased the moment deletion is requested, because unlike a List there is no in-app way to undo a transcript's removal, so holding it for the same window buys nothing.

## Consequences

- A grant-holder can lose a List they actively use, through no action of their own, purely because someone else deleted their Account — worth stating plainly since a future reader might otherwise assume this was an oversight rather than a deliberate rejection of auto-transfer.
- `CONTEXT.md` gains an **Account Deletion** entry; Quarantine, Photo, Account, Watch, and Voice Entry cross-reference it.
- The `appAccountToken` linkage (#7) is allowed to go with the deleted Account with no reconciliation kept — a late App Store server notification arriving after deletion has no Entitlement left to adjust either way.
