# A List's identity and its Schema share one edit screen, not one concept

An owner editing an existing List reasonably expects one place to change everything about it — its
Name, description, icon and Visibility, alongside its Fields and Rating switch. We decided the
edit flow presents both together, shaped like the create-List flow, but **Name, description, icon
and Visibility are not part of the Schema** — they stay a separate concept, edited through a
separate path underneath the shared screen.

The reason is ADR-0002: Schema's "governs future writes, never touches stored data" rule exists
because Fields and Options have live Entry data hanging off them that a narrowing change could
otherwise destroy. Name and description carry no such hazard — renaming a List has no consequence
chain at all. Visibility already has its own fully-specified one (revoking the Share Link, dropping
the List from the owner's Profile, turning Watchers into dead tiles — see Sharing/Watch), unrelated
to ADR-0002's reasoning. Folding any of them into "Schema" would blur a term that is deliberately
narrow and load-bearing for that rule.

## Considered options

- **Broaden Schema to mean the List's whole configuration.** Rejected: Schema's value is precisely
  that it's narrow enough for ADR-0002's rule to apply uniformly to everything it covers. Adding
  attributes with no Entry-safety story would make "is this governed by ADR-0002?" a per-attribute
  question instead of a one-word answer.
- **Keep them on fully separate screens**, as the original #43 implementation had it (no way to
  edit Name/Visibility at all yet). Rejected: matches neither the create flow's shape nor how an
  owner thinks about "editing my List."
- **One screen, two concepts (chosen).**

## Consequences

- The edit-List screen embeds the Schema builder alongside List-identity fields, but the two update
  paths stay independent — a List-identity change never touches `SchemaDraft`, and a Schema change
  never touches Name/description/icon/Visibility.
- ADR-0002's guarantees do not extend to Name, description, icon, or Visibility. A future reader
  seeing them next to Field cards on one screen should not assume they follow Type-lock-style
  non-destructive-change rules — they don't; they're just always freely overwritable, same as in
  the create flow today.
