# Photo storage objects are hard-deleted; their rows stay soft-deleted

ADR-0001 established client UUIDs and soft delete on every row as a project-wide convention. #21 carves out one exception: when a **Photo** is removed, or its **Entry** is soft-deleted, the storage object holding its bytes is deleted irrecoverably, within minutes (see Consequences), even though the corresponding database row follows the usual soft-delete rule. This is deliberate, not an oversight — a future reader who finds Photos treated differently from every other row should know why.

## Why

Two reasons, both load-bearing:

- **#7's Entitlement model relies on it.** Storage and egress are deliberately unmetered, on the premise that bytes are structurally bounded by (Entry cap × Photos per Field × the fixed downscale size). That bound only holds if deleting a Photo actually reclaims its bytes; if the storage object survived under soft delete like everything else, a user could delete-and-recreate Photos indefinitely and accumulate unbounded storage the cap was never actually capping.
- **It's what makes Share Link revocation, Quarantine, and Account deletion true.** #23 already established that a public bucket would make these promises false because the bytes stay reachable regardless of what the database says. The same logic applies one level down: a soft-deleted Photo row pointing at storage bytes that still exist is the same failure in miniature.

## Consequences

- Photos are the one place in Stelli where "deleted" means the bytes are actually gone, not just hidden — there is no undelete for a Photo the way there is for an Entry or a Field.
- A future audit trail or "recently deleted" feature covering Entries/Fields cannot be extended to Photos without a real design change (e.g. a soft-delete-then-sweep window), not just a flag flip.
- Deleting a Photo **Field** is a Photo deletion (#103): every Photo in it is removed with it, bytes and all. Unlike other Field values, which a deleted Field keeps for backend recovery (ADR-0002), its Photos are not kept — the Field never comes back, so the bytes would only sit outside the Entry cap's bound. The sweep likewise counts a Photo in a deleted Field or Entry as claiming nothing.
- A List icon that is a photo follows the same rule (#105): its bytes sit in the same private bucket, and replacing or removing the icon, or deleting the List, deletes them. It shares the reasons — an icon outliving its List would break Account Deletion's promise the same way.
- A profile picture follows it too (#91): same bucket, and replacing or removing it, or the Account being deleted, deletes its bytes — for the same reason.
- "Gone" means gone within minutes, not in the same instant (#102). The purge's Storage delete can fail, so every purge is recorded and a pg_cron sweep resends it until Storage confirms the object is gone. The same sweep deletes any bytes in the bucket that no live Photo, List icon or profile picture claims.
