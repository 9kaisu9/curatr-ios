# Fixed value-table layout for user-defined Schemas

Stelli lets a user invent their own **Schema** of **Fields** at runtime, and its core interaction is
sorting and filtering a **List** by one of those Fields. The obvious model — give each List its own
table, with real `name` and `rating` columns — is closed to us: Core Data forbids mutating a model
once it is in use, and CloudKit rejects unknown record types from a production client. So **the
storage layout is fixed at compile time and only its contents vary per user**: `list`, `field`,
`field_option`, `entry`, `field_value`, `media`. Adding a Field is an `INSERT`, never a migration.

## Considered options

- **A table per List.** Reads beautifully, and is a trap. Ruled out by the two framework limits above,
  and it would turn every user Schema edit into a live database migration on a stranger's phone.
- **One JSON blob per Entry.** Cheapest to write, worst at the one interaction the app exists for.
  Sorting a List by a user-defined Field means unpacking every row first.
- **A fixed value table (chosen).** The standard relational answer to user-defined fields. Filtering
  and sorting by a Field the user invented is an ordinary indexed query with a runtime parameter.

Full comparison, with sources: `docs/research/schema-persistence.md`.

## Consequences

- **A user changing their Schema is data, not schema.** No migration, no version, no risk. This is
  the single strongest reason for the layout and it applies on the server as much as on the device.
- **The layout survived being ported to Postgres**, and settled the backend argument on the way:
  because each Field value of each Entry is its own row, two people editing different Fields of the
  same Entry are two `UPDATE`s to two different rows. Field-granular last-write-wins falls out of the
  row layout rather than out of merge code, which is what let #6 choose Supabase over Firestore
  without paying for convergence machinery.
- **One rule cannot be expressed as a constraint.** A Multi-Select stores one row per selected option,
  so `field_value` allows several rows per (Entry, Field) and a Single-Select holding two options is
  permitted by the database. That rule lives in the write path instead. Accepted knowingly: the only
  writer is our own client, and the failure mode is a display glitch repairable with one query.
- **Photos are not values.** They live in their own `media` table attached to the Entry, which is what
  keeps the typed-column approach from having to model a composite value.
