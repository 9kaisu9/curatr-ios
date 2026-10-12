# An owner deletes a List outright, not softly

#112 gave an owner a way to delete one of their **Lists**. ADR-0001 makes soft delete the convention for every row, and Entries and Fields follow it. A List deleted by its owner doesn't: its row, and everything hanging off it, goes outright.

This extends ADR-0007 rather than contradicting ADR-0001 by accident. ADR-0007 already deletes Lists outright when Account Deletion's grace window closes. An owner deleting a single List is the same deletion, only sooner, and it uses the same path to get there.

## Considered options

- **Soft delete, as Entries and Fields do.** Rejected. Every List read would need a `deleted_at` filter: the owner's, a grant-holder's, a Watcher's, and the Share Link page's. A missed filter leaks a deleted List. The List's Photos would also need a purge path of their own, because the `photo_purge_on_delete` and `list_icon_purge_on_delete` triggers fire only when a row is actually deleted. Soft delete would buy backend recovery for something the product never offers to restore.
- **Delete outright (chosen).** The schema already expects it. `entry`, `field`, `list_grant`, `grant_link`, `share_link` and the icon all cascade from `list`. The Photo purge triggers name "a cascade from its List" as a case they handle. `watch.list_id` deliberately has no foreign key, so a Watcher keeps a dead tile.

## Consequences

- A deleted List can't be recovered, even by the operator. The confirmation dialog says so.
- Deletion goes through the owner-only `delete_list` RPC. `list` still has no DELETE policy, so that RPC is the only way to delete a List.
- Whether a Quarantined Account may delete its own Lists is left to #93. Today nothing blocks it.
