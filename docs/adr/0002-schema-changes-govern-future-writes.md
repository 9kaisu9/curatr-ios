# Schema changes govern future writes, never stored values

A user invents their own **Schema** and then changes their mind — usually after twenty **Entries**
already exist. The tempting reading is that a Schema is a contract every Entry must satisfy, which
makes a narrowing change (tightening a **Number**'s bounds, retiring an **Option**, making a Field
required) into a data problem: existing rows now violate the contract, and something must be done to
them. **We reject that reading.** A Schema governs what can be entered next and never reaches
backwards. Nothing is clamped, rewritten, invalidated or flagged, and **there are no Schema versions
— a Schema changes in place.**

## Considered options

- **Clamp on narrowing.** A 150 in a Field narrowed to 1–50 silently becomes 50. Rejected outright:
  it is the only option that destroys a user's data without telling them.
- **Block the narrowing while offending Entries exist.** Honest, but it makes a reasonable change
  impossible without hand-editing every Entry first, and offers no path for a List of any size.
- **Retain and mark out-of-range.** Needs a non-conformance state modelled, rendered and explained,
  for a rare and self-inflicted case where the value sorts and filters perfectly well as it is.
- **Version the Schema** so each Entry is read under the rules it was written against. The general
  answer, and the expensive one.
- **Bounds and Options are entry-time configuration, not validation of stored values (chosen).**

## Consequences

- **Versioning becomes unnecessary rather than deferred.** Versions exist to interpret old data under
  old rules, but under this rule values were never validated against Schema configuration, so there
  are no old rules to reconstruct. A `field_value` row is self-describing given the current `field`
  and `field_option` rows — and both are retained, because Fields soft-delete and Options retire.
  Two things would reopen this: a **Schema audit trail**, and a stable Schema view for **Share Link**
  readers during a change. Neither is in v1.
- **A List can hold Entries its own Schema would now reject.** Accepted, and load-bearing: it is the
  price of never destroying data, and it is invisible in ordinary use because such a value still
  sorts, filters and displays normally.
- **Validation splits by what the constraint is about.** *Required* is Entry-level completeness, so it
  is checked against the whole Entry on save — an Entry predating the rule becomes complete the next
  time it is edited, and the List converges. *Bounds* are value-level well-formedness, so they are
  checked only against values actually being written; an out-of-range value you did not touch never
  blocks an unrelated edit. Stated to the user as: *fix what you touched, plus anything the Entry is
  missing.*
- **The exemption we did not take.** Permanently exempting pre-existing Entries from a new `required`
  is cheap to build — it is an INSERT-vs-UPDATE check, not versioning. It was rejected because an
  exempt Entry is a permanent hole, and a List that never becomes conformant makes `required` a lie
  to everyone reading it, including grant-holders who cannot see why.
- **Single-Select → Multi-Select is the one permitted Type change**, and only under this layout. It
  moves no rows: `field_value` already stores one row per selected Option, so a Single-Select is
  simply a Multi-Select capped at one. The cap lives in the write path (ADR-0001 records the same
  thing about the constraint that cannot be expressed in the database), so the conversion is a
  configuration flip. This is a deliberate exception to the blanket ban on Type changes, which was
  decided before the value-table layout existed.
- **Collision on restore is resolved by merging, and only for Options.** An Option is a label: two
  live Options with one name are indistinguishable in a picker, which is a genuine integrity problem
  rather than a cosmetic one. Restoring absorbs the live twin, repointing its Entries and deduping
  the Multi-Select case where one Entry ends up holding both. Fields do not merge — they are
  containers whose Types and Option sets may be incompatible — so a Field restore into a taken name
  requires a rename.
