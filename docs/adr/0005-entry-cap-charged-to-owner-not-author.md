# The Entry cap is charged to the List owner, never to whoever writes

Sharing means an Entry can be added by someone other than the List's owner (#15's edit grants). #7 fixed the Entry-cap mechanism before that case was considered: a `BEFORE INSERT` trigger counting entries by `list.account_id`, with no `author_id` on the row at all (#15 deliberately left per-Entry authorship deferred). We could have added authorship and charged the writer instead, or split the difference and charged both. We chose **owner-pays, exclusively** — the cap is a property of the List's storage footprint, not of who happened to type an Entry, and it needs no schema change. An edit grant-holder is blocked from adding once the owner is at the ceiling, with no exemption, mirroring the owner/grant-holder split ADR-0002 already set for Schema-change validation. Voice Entry stays the mirror opposite: charged to whoever speaks it, since that's a personal allowance, not a storage cost.

## Consequences

A grant-holder can be blocked from writing to a List for a cap that is not theirs and that they cannot see the state of; the block message stays generic and never discloses the owner's plan or cap standing to them.
