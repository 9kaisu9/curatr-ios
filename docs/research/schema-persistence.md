# Storing user-defined Schemas on device

**Ticket:** #11 — How should user-defined Schemas be stored on the device?
**Date:** 2026-08-17
**Status:** Research complete. Recommendation below is a proposal, not yet an ADR.

Every factual claim below links to the source that owns it (Apple developer documentation,
SQLite documentation, PostgreSQL documentation, Firebase documentation, or the GRDB
repository). Anything I could not confirm from such a source is listed under
[What I could not verify](#what-i-could-not-verify) rather than being stated as fact.

---

## Summary

Stelli's core interaction is *filter and sort a **List** by a **Field** the user invented at
runtime* ("restaurants rated 4+"). That single requirement decides this question, because it
is the thing Apple's persistence frameworks are least willing to do.

The finding in one line: **the storage layout must be fixed at compile time; only the
*contents* of that layout may vary per user.** Every option that tries to make the storage
layout itself mirror the user's **Schema** — one table or one entity per **List** — breaks on
something concrete and verifiable: Core Data forbids mutating a model once it is in use, and
CloudKit forbids a production client from inventing new record types.

That leaves two viable layouts, both of which use a small fixed set of tables:

- **Value table (EAV)** — one row per (**Entry**, **Field**) pair, with a typed value column.
- **JSON document** — one JSON blob per **Entry**, keyed by **Field** id.

Ranked recommendation:

1. **GRDB (SQLite directly), fixed value-table layout, JSON only for non-queryable payloads.**
   Filtering and sorting by a user-defined **Field** becomes an ordinary indexed SQL query with
   a runtime parameter. Nothing is awkward. Cost: you write the plumbing, and you give up
   Apple's automatic CloudKit mirroring.
2. **SwiftData, fixed value-table layout.** Best documentation and the gentlest learning curve,
   and it filters correctly — but *sorting* by a user-defined **Field** is the weak spot
   (see [SwiftData](#1-swiftdata)). Acceptable while **Lists** are small.
3. **Core Data, fixed value-table layout.** Same shape as (2) with a genuinely dynamic,
   string-keyed query API — strictly more capable, materially uglier, and largely superseded
   by SwiftData for a newcomer.
4. **Core Data with a runtime-built model** (one entity per **List**). Verified to be a real,
   documented capability — and verified to be a trap. Do not.
5. **JSON blob as the only representation.** Cheapest to write, worst at the app's core
   interaction. Fine as an *adjunct*, wrong as *the* model.

---

## Vocabulary primer

The reader has not written Swift. These are the terms the rest of the document leans on.

| Term | What it actually means |
| --- | --- |
| **Compile time** | When the app is *built*, on the developer's machine. |
| **Runtime** | When the app is *running*, on a user's phone. Everything the user does is runtime. |
| **Type / class** | A named shape for data, written in source code. `Restaurant` with a `name` and a `rating` is a type. Types are fixed at compile time. |
| **Macro** (`@Model`, `#Predicate`) | Code that rewrites your source code during the build. Because it runs at build time, a macro cannot see anything the user will later invent. |
| **Schema** (framework sense) | The framework's description of the storage layout. Careful: Stelli's domain uses **Schema** for the *user's* Field set. This document says "storage layout" for the framework sense. |
| **KeyPath** (`\Restaurant.rating`) | A typed reference to one property of one type, written with a `\`. Introduced by [SE-0161](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0161-key-paths.md), which replaced Objective-C's string-based key paths precisely to get compile-time type checking. There is no supported way to build a Swift `KeyPath` from a `String` the user typed. |
| **Key-value coding (KVC)** | The *older* Objective-C mechanism: read/write a property by its `String` name at runtime. Survives in Core Data ([`value(forKey:)`](https://developer.apple.com/documentation/coredata/nsmanagedobject/value(forkey:))). This is the escape hatch SwiftData does not have. |
| **Predicate** | A filter condition ("rating >= 4"). |
| **Migration** | Rewriting an existing database file on a user's phone when the storage layout changes. |
| **EAV** | Entity-Attribute-Value: instead of a `rating` column, a generic table of `(entry, field, value)` rows. The standard relational answer to user-defined fields. |

### The three candidate layouts

Every option below is really a choice of one of these three:

- **A. Layout mirrors the user's Schema.** A **List** called "Restaurants" gets its own table or
  entity with real `name` / `rating` columns. Reads beautifully. Requires creating storage
  structures at runtime.
- **B. Value table (EAV).** Fixed tables: `list`, `field`, `entry`, `field_value`. Adding a
  **Field** inserts a row into `field`; setting a value inserts a row into `field_value`. The
  storage layout never changes.
- **C. JSON document.** Fixed tables: `list`, `field`, `entry` — and `entry` has one column
  holding a JSON object keyed by **Field** id.

---

## 1. SwiftData

SwiftData is Apple's current persistence framework: *"Combining Core Data's proven persistence
technology and Swift's modern concurrency features"*
([SwiftData overview](https://developer.apple.com/documentation/swiftdata)).

### Does it handle runtime-defined fields?

**No, not directly.** Models are declared by attaching the `@Model` macro to a Swift class:
*"At build time, the macro expands to provide conformance to the `PersistentModel` and
`Observable` protocols"* ([`@Model`](https://developer.apple.com/documentation/swiftdata/model())).
Build time is the wrong time — the user has not invented their **Fields** yet.

There is a tantalising exception worth reporting because it looks like a solution and is not.
`Schema.Entity` has a genuinely runtime initialiser, `init(_ name: String, properties: any SchemaProperty...)`
([Schema.Entity](https://developer.apple.com/documentation/swiftdata/schema/entity)), and
`Schema.Attribute` has `init(name:originalName:options:valueType:defaultValue:hashModifier:)`
where `valueType` is `any Any.Type` — a type value, not a `KeyPath`
([Schema.Attribute](https://developer.apple.com/documentation/swiftdata/schema/attribute)).
`Schema` itself accepts these: `init(Schema.Entity..., version: Schema.Version)`
([Schema](https://developer.apple.com/documentation/swiftdata/schema)). So you *can* describe an
entity at runtime.

You cannot then *use* it. Every operation on data is generic over a compile-time type:
`func insert<T>(_ model: T)`, `func fetch<T>(_ descriptor: FetchDescriptor<T>) throws -> [T]`
([ModelContext](https://developer.apple.com/documentation/swiftdata/modelcontext)), and
`struct FetchDescriptor<T> where T : PersistentModel`
([FetchDescriptor](https://developer.apple.com/documentation/swiftdata/fetchdescriptor)).
`PersistentModel` is *"An interface that enables SwiftData to manage a **Swift class** as a stored
model"* ([PersistentModel](https://developer.apple.com/documentation/swiftdata/persistentmodel)).
There is no string-keyed door. Layout **A** is closed in SwiftData.

### Is EAV the standard workaround?

I could not find an Apple document that names EAV or endorses it (see
[What I could not verify](#what-i-could-not-verify)). But it is the only layout the API permits:
fixed model classes `List`, `Field`, `Entry`, `FieldValue`, where `FieldValue` carries a `fieldID`
plus one typed slot per **Field Type** (`text`, `number`, `date`, `boolean`, `selection`, …), all
optional.

### Querying, sorting and filtering by a user-defined Field

This is where SwiftData's cleanliness costs you.

**Filtering — works, awkwardly.** `#Predicate` is *"transformed into a predicate at compile
time"* and *"the code in the closure isn't run as part of your program"*
([Predicate](https://developer.apple.com/documentation/foundation/predicate)). So you cannot
write `entry.rating >= 4` for a **Field** named at runtime. What you *can* write is a nested
expression over the relationship — the documentation's own example nests a `contains { … }`
over a to-many relationship. In Stelli's shape that becomes, in essence, "**Entries** whose
values contain one where `fieldID == <captured id>` and `number >= <captured 4>`". The `fieldID`
and the `4` are runtime *values* captured from surrounding constants, which predicates permit;
only the *structure* is fixed. Filtering therefore survives.

**Sorting — this is the problem.** Sort order is expressed with `SortDescriptor`, and every
initialiser takes a `KeyPath`: `init(any KeyPath<Compared, Int> & Sendable, order: SortOrder)`
and friends ([SortDescriptor](https://developer.apple.com/documentation/foundation/sortdescriptor)).
There is no `String`-keyed initialiser, and Swift `KeyPath`s are compile-time constructs
([SE-0161](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0161-key-paths.md)).
"Sort **Entries** by *the* `FieldValue` whose `fieldID` is X" is not expressible as a `KeyPath`
from `Entry`.

Two workarounds, both real, both with costs:

- **Sort in memory.** Fetch matching **Entries**, then sort the Swift array. Correct, trivial to
  write, and fine for a personal restaurants list. It defeats `fetchLimit`/`fetchOffset`
  ([FetchDescriptor](https://developer.apple.com/documentation/swiftdata/fetchdescriptor)) — you
  must load the whole **List** before you can show the first page.
- **Invert the fetch.** Fetch `FieldValue` objects instead: filter `fieldID == X`, sort by
  `\FieldValue.number` (a legitimate compile-time `KeyPath` on the `FieldValue` class), then read
  each one's `entry` relationship. Sorting now happens in the database and paginates. Combining a
  filter on **Field** A with a sort on **Field** B needs two fetches and an intersection.

The second workaround is the one to design for, and it is worth knowing on day one rather than
discovering at the point the sort button is built.

### Migration

Two different things share the word, and conflating them is the main risk here.

- **Developer storage-layout changes** use `VersionedSchema` (which declares
  `static var models: [any PersistentModel.Type]`,
  [VersionedSchema](https://developer.apple.com/documentation/swiftdata/versionedschema)),
  `SchemaMigrationPlan` ([docs](https://developer.apple.com/documentation/swiftdata/schemamigrationplan)),
  and `MigrationStage.lightweight` / `.custom`
  ([MigrationStage](https://developer.apple.com/documentation/swiftdata/migrationstage)).
- **User Schema changes** — a user adding a "Vibe" **Field** — under layout **B** are *just data*.
  No storage-layout version, no migration, no risk. This is the single strongest argument for EAV
  over layout **A**, and it applies to every option in this document.

### Backend and sync

SwiftData syncs to CloudKit, with documented constraints on the model
([Syncing model data across a person's devices](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)):
the `.unique` attribute option is unsupported; all relationships must be optional; inverses must
be set explicitly; the `.deny` delete rule is unsupported. An EAV layout satisfies all of these
easily (make every relationship optional), at the price of losing database-enforced uniqueness —
you enforce "one value per (**Entry**, **Field**)" in your own code instead.

Non-Apple backends (Supabase/Firebase) are *not* blocked by SwiftData, but you get no help: you
write the sync loop yourself against SwiftData's API.

An escape hatch worth recording: SwiftData and Core Data can share one store file. Apple's
coexistence sample sets the same `description.url` for both stacks and notes SwiftData enables
persistent history tracking automatically while Core Data does not
([Adopting SwiftData for a Core Data app](https://developer.apple.com/documentation/coredata/adopting-swiftdata-for-a-core-data-app)).
So "start in SwiftData, drop to Core Data where it is too restrictive" is a documented path.

### Suitability for a first Swift project

Best in class. Newest framework, most tutorials, integrates with SwiftUI via `@Query`. Failure
modes are mixed: macro misuse fails at build time with clear compiler errors (loud, early, good);
runtime problems surface as `SwiftDataError`
([SwiftData symbol list](https://developer.apple.com/documentation/swiftdata)). The dangerous
failure is silent-by-design: nothing warns you that sorting by a runtime **Field** is unreachable.
You find out when you try to write it.

---

## 2. Core Data

### Is a runtime-constructed model genuinely usable?

**Yes — the capability is real and documented; no — it is not the right answer here.**

The capability is unambiguous. *"You typically create managed object models using the data
modeling tool in Xcode, but it's possible to build a model programmatically if needed"*
([NSManagedObjectModel](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel)).
Apple published working code for exactly this — allocate an `NSEntityDescription`, `setName:`,
`setManagedObjectClassName:`, build `NSAttributeDescription`s, `setProperties:`, then
`setEntities:` on a fresh `NSManagedObjectModel`
([Creating the Managed Object Model](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreDataUtilityTutorial/Articles/03_createModel.html)).
Note that page is explicitly retired and marked as no longer representing best practice.

And the query surface is *fully dynamic*, which is the thing SwiftData lacks:

- `convenience init(entityName: String)` on `NSFetchRequest`; `propertiesToFetch` accepts
  *"string property names"* ([NSFetchRequest](https://developer.apple.com/documentation/coredata/nsfetchrequest)).
- `NSPredicate(format:)` supports `%K` for a key path supplied at runtime
  ([NSPredicate](https://developer.apple.com/documentation/foundation/nspredicate)).
- `NSSortDescriptor(key: String?, ascending: Bool)` — a string-keyed sort
  ([NSSortDescriptor](https://developer.apple.com/documentation/foundation/nssortdescriptor)).
- `value(forKey:)` / `setValue(_:forKey:)` read and write properties by name; on `NSManagedObject`
  they *"access the managed object's generic dictionary storage"*
  ([value(forKey:)](https://developer.apple.com/documentation/coredata/nsmanagedobject/value(forkey:))).

So layout **A** — one entity per **List**, with real typed attributes named after the user's
**Fields** — is *expressible*. Here is why it should still be rejected.

**1. The model freezes the instant you use it.** *"Managed object models are editable until they
are used by an object graph manager… once a model is being used, it must not be changed. This is
enforced at runtime… Any attempt to mutate a model or any of its sub-objects after that point
throws an exception. If you need to modify a model that's in use, create a copy, modify the copy,
and then discard the objects with the old model"*
([NSManagedObjectModel](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel);
the same wording appears on
[NSAttributeDescription](https://developer.apple.com/documentation/coredata/nsattributedescription)
and [NSEntityDescription](https://developer.apple.com/documentation/coredata/nsentitydescription)).
Every time a user adds a **Field**, you must tear down and rebuild the entire Core Data stack.

**2. The exception is not catchable.** That "throws an exception" is an Objective-C exception, not
a Swift error. Apple states plainly: *"there's no safe way to recover from Objective-C exceptions
in Swift. To handle Objective-C exceptions, write Objective-C code that catches exceptions before
they reach any Swift code"*
([Handling Cocoa Errors in Swift](https://developer.apple.com/documentation/swift/handling-cocoa-errors-in-swift)).
For a first Swift project this means: a mistake here is an uncatchable crash, and the documented
fix is to write Objective-C.

**3. Changing the model invalidates the store.** *"Because a model describes the structure of the
data in a persistent store, changing any parts of a model that alters the schema renders it
incompatible with (and so unable to open) the stores it previously created… If you add a new
entity or a new attribute to an existing entity, you cannot open old stores"*
([NSManagedObjectModel](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel)).
Compatibility is decided by hashes: the entity version hash covers the entity name, superentity
hash, abstract status, *"version hashes of all properties"* and any version-hash modifier
([versionHash](https://developer.apple.com/documentation/coredata/nsentitydescription/versionhash)),
and *"Core Data uses the dictionary of version hash information to determine schema
compatibility"*
([entityVersionHashesByName](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel/entityversionhashesbyname)).
So under layout **A**, *every user Field addition is a database migration on the user's phone.*

**4. The automatic migration path does not cover runtime models.** Lightweight migration can infer
attribute additions, removals, renames and optionality changes, driven by
`NSMigratePersistentStoresAutomaticallyOption` and `NSInferMappingModelAutomaticallyOption` — but
it carries a stated limitation: *"Core Data must be able to find the source and destination models
at runtime… in bundles returned by `NSBundle`'s `allBundles` and `allFrameworks` methods. If you
store models elsewhere, you must use `NSMigrationManager` manually"*
([Lightweight Migration](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreDataVersioning/Articles/vmLightweightMigration.html)).
A model built in memory from user data is *not* in a bundle. You would have to reconstruct each
user's previous model from your own records and drive `NSMigrationManager` by hand — advanced
Core Data work, on the phone, per user, per **Field** edit.

**5. It is incompatible with CloudKit.** See [Sync](#cross-cutting-backend-and-sync) — CloudKit
refuses unknown record types in production, and per-**List** entities are precisely unknown record
types.

**Core Data with a *fixed* EAV layout, however, is solid**, and better than SwiftData at the one
thing SwiftData is weak at: string-keyed predicates and sort descriptors mean sort keys can be
chosen at runtime without a `KeyPath`. The price is Objective-C-era ergonomics
(`value(forKey:)` returns `Any?`, format-string predicates fail at runtime rather than build time)
and a much thinner supply of modern tutorials.

### Backend and sync

`NSPersistentCloudKitContainer` *"mirrors select persistent stores to a CloudKit private
database"* ([docs](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer)),
requiring an `NSSQLiteStoreType` store, and *"Core Data owns the CloudKit schema created from the
Core Data model"* — with the blunt consequence that *"Apps using CloudKit cannot use Core Data
with CloudKit with existing CloudKit containers"*
([Mirroring a Core Data store with CloudKit](https://developer.apple.com/documentation/coredata/mirroring-a-core-data-store-with-cloudkit)).
Model requirements: unique constraints unsupported; `Undefined` and `objectID` attribute types
unsupported; all relationships optional and with an inverse; the Deny delete rule unsupported
([Creating a Core Data model for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit)).

---

## 3. SQLite directly (GRDB)

GRDB is *"a toolkit for SQLite databases, with a focus on application development"*, in
continuous development since 2015, offering record protocols, `ValueObservation` change
notifications, migrations, full-text search and SQLCipher encryption
([GRDB README](https://github.com/groue/GRDB.swift)).

### Querying, sorting and filtering by a user-defined Field

**This is the option where the core interaction stops being a problem.** SQL takes column names
and values as runtime parameters by nature; there is no compile-time type to fight. Both viable
layouts are directly supported:

**Value table (B).** A fixed `field_value` table with `entry_id`, `field_id` and typed columns.
"Restaurants rated 4+, sorted by rating" is one indexed join with `field_id` and the threshold as
bound parameters, `ORDER BY` in SQL, `LIMIT`/`OFFSET` for paging. GRDB's schema builder creates
these tables in migrations, and its query interface composes columns from names — the
documentation's own examples use `Column("score")`
([Query interface](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/QueryInterface.md)),
with raw SQL and SQL interpolation available whenever the builder is not enough
([README](https://github.com/groue/GRDB.swift)).

**JSON (C), with indexes.** GRDB has first-class JSON support: declare the column with `.jsonText`
(*".jsonText and .text are equivalent, because both build a TEXT column in SQL. Yet the former
better describes the intent"*), then index a path inside it:

```swift
try db.create(
    index: "player_on_country",
    on: "player",
    expressions: [JSONColumn("address")["country"]])
```

([GRDB JSON documentation](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/JSON.md)).
That page also warns that SQLite's JSON functions *"are documented to throw errors if any of their
arguments are binary blobs. That's the reason why it is recommended to store JSON as text"*, and
notes these functions require iOS 16+ (SQLite ships with the OS).

**Per-List tables (A) are also possible here** — SQLite supports `ALTER TABLE ... ADD COLUMN`
([ALTER TABLE](https://www.sqlite.org/lang_altertable.html)), and the column limit is generous
(`SQLITE_MAX_COLUMN` defaults to 2000, max 32767 —
[Limits](https://www.sqlite.org/limits.html)). I still recommend against it: runtime DDL per
**List** makes every sync and backup path bespoke, and `DROP COLUMN` is refused when the column is
indexed or part of a generated column expression
([ALTER TABLE](https://www.sqlite.org/lang_altertable.html)) — i.e. exactly the columns you would
have indexed for sorting.

### The migration story

`DatabaseMigrator` registers ordered migrations, runs each in its own transaction, records history
in the database, and cannot run backwards. Its one loud rule: *"A good migration is a migration
that is never modified once it has shipped"*
([Migrations](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/Migrations.md)).
Because the layout is fixed, migrations track *your* releases, not the user's **Schema** edits.

### Backend and sync

**This is the real cost.** GRDB gives up `NSPersistentCloudKitContainer`, which only mirrors Core
Data stores ([docs](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer)).
If the sibling ticket picks CloudKit, GRDB means talking to CloudKit's own record API and owning
the merge logic. If it picks Supabase or Firebase — where you were going to own the sync loop
anyway — GRDB costs nothing extra and helps: you control the on-disk shape, so you can store
server ids, dirty flags and tombstones as first-class columns, which the Apple frameworks make
awkward.

### Suitability for a first Swift project

Mixed, and honestly so. Documentation quality is excellent — the DocC set covers concurrency,
schema recommendations, observation, migrations, JSON and full-text search
([Documentation index](https://github.com/groue/GRDB.swift/tree/master/GRDB/Documentation.docc)) —
but it teaches *GRDB*, and assumes you know SQL. Failure behaviour is good for a beginner: GRDB
surfaces Swift `throw`n errors rather than the uncatchable Objective-C exceptions Core Data uses
([Handling Cocoa Errors in Swift](https://developer.apple.com/documentation/swift/handling-cocoa-errors-in-swift)).
The catch is that a malformed query fails at runtime, not at build time.

Note GRDB's schema guidance pushes toward explicit primary keys and conventional naming and does
*not* advocate flexible schemas
([Schema recommendations](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/DatabaseSchemaRecommendations.md))
— consistent with the recommendation here: keep the layout fixed and conventional; put the
flexibility in the *rows*.

---

## 4. JSON blob

Store each **Entry**'s values as one JSON document keyed by **Field** id. Trivial to write. Here
is the bill.

### Sorting by a Number Range Field

`ORDER BY json_extract(values, '$.<fieldId>')`. SQLite has had JSON functions built in by default
since 3.38.0, with `->` returning JSON text and `->>` returning an SQL value
([JSON functions](https://www.sqlite.org/json1.html)). Without an index this is a full scan plus a
JSON parse per row. With one it can be fast — but the index must be an expression index, and
those come with an exacting rule: SQLite only uses one when *"the expression… appears in the WHERE
clause or ORDER BY clause exactly as written in the CREATE INDEX statement"*, allowing only
*"minor syntactic differences such as white-space changes"*. Their own example: an index on `x+y`
is **not** used by a query written `y+x=22`
([Indexes on expressions](https://www.sqlite.org/expridx.html)). Your index expression embeds a
specific **Field** id, so you need **one index per queryable Field**, created as DDL when the user
adds the **Field** — and query-generation code that reproduces the indexed expression
character-for-character. The equivalent trick, a `VIRTUAL` generated column over `json_extract`
plus an index on it, has the same shape: *"An index using one or more VIRTUAL generated columns is
an expression index"*, and generated columns require SQLite 3.31.0+
([Generated columns](https://www.sqlite.org/gencol.html)).

### The type-mixing trap

This is the subtle one, and it bites JSON and EAV single-column designs alike. SQLite sorts *by
storage class first*: *"NULL values come first. INTEGER and REAL values come next, interspersed in
numeric order. TEXT values follow in collating sequence order. BLOB values come last… No storage
class conversions occur before the sort"*
([Datatypes](https://www.sqlite.org/datatype3.html)). A column with no declared type has BLOB
affinity, which *"does not prefer one storage class over another and no attempt is made to coerce
data"*. So if a **Number Range** value ever lands as text, `"10"` sorts *after* `"9"` and *after*
every number. **Mitigation: use separate typed columns per Field Type, or cast explicitly
(`CAST(... AS REAL)`) in both the index expression and the query — remembering the exact-match
rule above.**

### Filtering by a Single-Select

Equality on `json_extract(values, '$.<fieldId>')` — fine, with the same indexing caveat.
**Multi-Select** is worse: the value is a JSON array, so "has tag X" needs `json_each()`
([JSON functions](https://www.sqlite.org/json1.html)), which an expression index does not help.
A separate join table for multi-select values is the pragmatic answer — at which point you have
partially rebuilt the value table.

### Where JSON genuinely wins

- **Sync payloads.** One document per **Entry** is exactly what a REST or document backend wants.
- **Firestore.** It automatically indexes *"ascending and descending indexes for each non-array,
  non-map subfield"* of a map, recursively
  ([Firestore index types](https://firebase.google.com/docs/firestore/query-data/index-overview)),
  so a map-of-values document is server-queryable with no index declarations — though compound
  queries still need manual composite indexes, and *"you can have at most one array field per
  index"*.
- **Postgres/Supabase.** `jsonb` *"stores data in a decomposed binary format"* and is far faster to
  query than `json` ([Supabase JSON guide](https://supabase.com/docs/guides/database/json));
  GIN indexes support containment and `jsonpath` match operators, `jsonb_path_ops` is smaller and
  usually faster, and B-tree indexes on `jsonb` are *"usually useful only if it's important to
  check equality of complete JSON documents"* — so range queries on one field want a B-tree
  expression index over `(data->>'field')`
  ([PostgreSQL jsonb indexing](https://www.postgresql.org/docs/current/datatype-json.html)).
- **Media and free text.** Values you will never sort or filter on should live in JSON regardless
  of layout.

**Verdict: adopt JSON for the payload, not for the query surface.**

---

## Comparison table

Assumes the *fixed-layout* form of each framework (value table), which is the only workable form.

| | SwiftData (EAV) | Core Data (EAV) | Core Data (runtime model) | GRDB / SQLite | JSON blob only |
| --- | --- | --- | --- | --- | --- |
| **Filter by user Field** | Yes — nested `contains` predicate; structure fixed, values runtime | Yes — `%K` string key paths, fully dynamic | Yes, natural | Yes — plain parameterised SQL | Yes, via `json_extract` |
| **Sort by user Field** | **Weak** — `SortDescriptor` needs a `KeyPath`; needs in-memory sort or an inverted fetch | Yes — `NSSortDescriptor(key:)` takes a `String` | Yes, natural | Yes — `ORDER BY`, indexed, paginates | Only with a per-Field expression index, exact-match rule |
| **Pagination with that sort** | Only via the inverted fetch | Yes | Yes | Yes | Yes, if indexed |
| **User adds a Field** | Insert a row. No migration | Insert a row. No migration | **Rebuild the stack + migrate the store, per user** | Insert a row. No migration | Write a JSON key (+ create an index) |
| **CloudKit (NSPersistentCloudKitContainer)** | Built in, with constraints | Built in, with constraints | **Blocked** — unknown record types rejected in production | Not available; hand-rolled | n/a (layout-dependent) |
| **Supabase / Firebase** | You write the sync loop | You write the sync loop | You write the sync loop | You write it, but with full control of the on-disk shape | Best payload fit |
| **Docs & tutorials for a first-time Swift dev** | Best | Dated but vast | Sparse; the key page is retired | Excellent, but assumes SQL | n/a |
| **How loudly it fails** | Build-time macro errors; `SwiftDataError` at runtime | Runtime format-string errors; **uncatchable ObjC exceptions** | **Uncatchable ObjC exceptions** | Swift `throw`n errors at runtime | Silent wrong answers (type-mix sorting) |
| **Plumbing to write** | Least | Medium | Most | Medium-high | Least |

---

## Cross-cutting: backend and sync

The sibling backend ticket and this one are coupled in exactly one place, and it is worth stating
loudly.

**CloudKit cannot accept a storage layout that mirrors user Schemas.** A `CKRecord` stores
key-value pairs and *"during development, you can add new keys and values at any time"* — but
*"the ability to add new keys is only possible during development. When you deploy to a production
environment, the server returns an error if you try to specify an unknown record type or try to
save a record that contains unknown keys"*
([CKRecord](https://developer.apple.com/documentation/cloudkit/ckrecord)). Core Data's own CloudKit
guidance says the same from the other side: after promotion to production, *"the record types and
their fields are immutable and exist for all time"*
([Creating a Core Data model for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit)).

A per-**List** record type is, by definition, a record type the server has never seen. **This rules
out layout A for any CloudKit future** — which is a strong reason to choose a fixed layout now,
before the backend ticket is decided.

The good news: a fixed layout keeps every backend open. The record types are `List`, `Field`,
`Entry`, `FieldValue` — a handful, declared once, promoted once.

Secondary points:

- **CloudKit server-side query** is limited. Predicates operate only on `NSString`, `NSData`,
  `NSDate`, `NSNumber`, `NSArray`, `CKRecord.Reference` and `CLLocation`, and the supported
  operators are a short list — comparisons, `BETWEEN`, `AND`/`NOT`, `BEGINSWITH`, `IN`,
  `CONTAINS`, plus `distanceToLocation:fromLocation:`
  ([CKQuery](https://developer.apple.com/documentation/cloudkit/ckquery)). Note `OR` is absent from
  that list. Since Stelli is offline-first for a user's own **Lists**, queries should run locally
  and CloudKit should be treated as transport — but **Publishing** (browsing other people's
  **Lists**) *would* need server-side query, and that is where the limits bite.
- **CloudKit types cover Stelli's Field Types well**: `CLLocation` for **Location**, `CKAsset` for
  **Media** (*"assets don't count toward"* the 1 MB record limit), `NSArray` for **Multi-Select**
  ([CKRecord](https://developer.apple.com/documentation/cloudkit/ckrecord)).
- **Media should not sit in the row** under any option. SwiftData offers the `.externalStorage`
  attribute option, which *"stores the property's value as binary data adjacent to the model
  storage"* ([Schema.Attribute.Option](https://developer.apple.com/documentation/swiftdata/schema/attribute/option));
  GRDB/SQLite would store a file path; CloudKit uses `CKAsset`.
- **Firestore's automatic indexing of map subfields** is the one place where a JSON-document layout
  is *better* than a value table server-side
  ([Firestore index types](https://firebase.google.com/docs/firestore/query-data/index-overview)).
  If Firebase wins the backend ticket, keeping a JSON projection of each **Entry** alongside the
  local value table is cheap and worth doing.

---

## Recommendation

### Ranked

1. **GRDB with a fixed value-table layout.** Choose this if the developer is willing to learn a
   modest amount of SQL, or if the backend ticket lands on Supabase or Firebase.
2. **SwiftData with a fixed value-table layout.** Choose this if learning velocity matters more
   than query power right now, or if the backend ticket lands on CloudKit and automatic mirroring
   is worth a lot. Design the sort path as the inverted `FieldValue` fetch from the start.
3. **Core Data with a fixed value-table layout.** Only if you need runtime-chosen sort keys *and*
   CloudKit mirroring in the same breath. It is the one combination the other two cannot deliver.
4. **Core Data with a runtime-built model.** No. Documented, real, and a trap.
5. **JSON blob as the sole representation.** No — but do use JSON *inside* whichever option wins.

### The proposed shape

Four tables/models, fixed forever, whichever framework wins:

- `list` — id, name, owning **Account**.
- `field` — id, list id, name, **Field Type**, display order, options (for Single/Multi-Select),
  min/max (for **Number Range**). The user's **Schema** is *rows here*.
- `entry` — id, list id, created/updated timestamps. Optionally a `values_json` column as a sync
  payload and for values never queried.
- `field_value` — id, entry id, field id, plus **separate typed columns**: `text_value`,
  `number_value` (REAL), `date_value`, `bool_value`, `select_value`, `lat`/`lon`, `media_ref`.
  Exactly one is populated per row.

Index `(field_id, number_value)`, `(field_id, text_value)`, `(field_id, date_value)`. Then
"restaurants rated 4+, best first" is one indexed query with the **Field** id bound at runtime.
**Multi-Select** gets its own row per selected option, which makes "has tag X" an index hit rather
than a JSON scan.

Two properties of this shape matter most:

- **Adding a Field is an INSERT, never a migration.** No store-compatibility hazard
  ([NSManagedObjectModel](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel)),
  no per-user DDL.
- **Separate typed columns dodge the storage-class sorting trap**
  ([Datatypes](https://www.sqlite.org/datatype3.html)) — a single generic `value` column would
  silently mis-sort mixed types, which is a bug the user would notice and you would not.

### Suggested next step

Before committing: build a throwaway prototype of the *sort* path with ~2,000 **Entries** across
~8 **Fields** — in SwiftData first, since it is the fastest to stand up. Measure the inverted
`FieldValue` fetch versus in-memory sorting. That single measurement resolves most of the
uncertainty flagged below, and it is a day's work rather than a week's.

---

## What I could not verify

Listed explicitly rather than guessed at.

1. **That EAV is Apple's *recommended* workaround for runtime-defined fields.** I found no Apple
   document that names entity-attribute-value or endorses it. The conclusion that it is the only
   workable layout is *derived* from the API signatures cited above
   ([ModelContext](https://developer.apple.com/documentation/swiftdata/modelcontext),
   [FetchDescriptor](https://developer.apple.com/documentation/swiftdata/fetchdescriptor),
   [PersistentModel](https://developer.apple.com/documentation/swiftdata/persistentmodel)), not
   quoted from Apple.
2. **Whether a `ModelContainer` built purely from runtime `Schema.Entity` values actually
   functions.** The initialisers exist ([Schema](https://developer.apple.com/documentation/swiftdata/schema),
   [Schema.Entity](https://developer.apple.com/documentation/swiftdata/schema/entity)), and Apple's
   documentation does not say what happens if no `PersistentModel` class backs an entity. Moot in
   practice — `ModelContext` offers no way to read or write such an entity — but I did not test it.
3. **Whether Core Data / SwiftData can sort a fetch by a value reached through a *to-many*
   relationship.** My claim that it cannot (hence the inverted-fetch workaround) is based on the
   `SortDescriptor` and `NSSortDescriptor` signatures, not on a statement in Apple's docs saying
   so. **This is the single most decision-relevant unverified item — prototype it.**
4. **Whether `NSPersistentCloudKitContainer` rejects a programmatically built model outright.** I
   found no direct statement. The conclusion that runtime models are unusable with CloudKit is
   inferred from CloudKit rejecting unknown record types in production
   ([CKRecord](https://developer.apple.com/documentation/cloudkit/ckrecord)) plus Core Data owning
   the CloudKit schema
   ([Mirroring a Core Data store with CloudKit](https://developer.apple.com/documentation/coredata/mirroring-a-core-data-store-with-cloudkit)).
   The inference is strong but it is an inference.
5. **Actual performance numbers.** No source gives EAV-join versus JSON-extract timings at
   Stelli's data sizes. All performance statements here are about *asymptotics and index
   eligibility*, not measured latency.
6. **Which SQLite version ships with which iOS version.** GRDB documents its JSON functions as
   iOS 16+ ([JSON](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/JSON.md));
   I could not find an Apple document mapping iOS releases to SQLite versions, which matters for
   JSONB (SQLite 3.45.0+) and generated columns (3.31.0+).
7. **Supabase's offline-first story.** Out of scope for this ticket and not investigated. The
   [Supabase JSON guide](https://supabase.com/docs/guides/database/json) I cited covers querying
   only, and did not discuss indexing at all — the indexing claims come from
   [PostgreSQL's own documentation](https://www.postgresql.org/docs/current/datatype-json.html).
8. **Firestore's per-document index-entry limits.** The
   [index types page](https://firebase.google.com/docs/firestore/query-data/index-overview)
   documents automatic map-subfield indexing but I did not confirm the quota ceilings, which could
   matter for **Lists** with many **Fields**.
9. **Whether `Column` in GRDB has a public `String` initialiser.** Every GRDB doc example writes
   `Column("score")`, which implies it; I did not locate the declaration in source to confirm.

---

## Sources

**SwiftData** —
[Overview](https://developer.apple.com/documentation/swiftdata) ·
[@Model](https://developer.apple.com/documentation/swiftdata/model()) ·
[PersistentModel](https://developer.apple.com/documentation/swiftdata/persistentmodel) ·
[Schema](https://developer.apple.com/documentation/swiftdata/schema) ·
[Schema.Entity](https://developer.apple.com/documentation/swiftdata/schema/entity) ·
[Schema.Attribute](https://developer.apple.com/documentation/swiftdata/schema/attribute) ·
[Schema.Attribute.Option](https://developer.apple.com/documentation/swiftdata/schema/attribute/option) ·
[ModelContext](https://developer.apple.com/documentation/swiftdata/modelcontext) ·
[FetchDescriptor](https://developer.apple.com/documentation/swiftdata/fetchdescriptor) ·
[VersionedSchema](https://developer.apple.com/documentation/swiftdata/versionedschema) ·
[SchemaMigrationPlan](https://developer.apple.com/documentation/swiftdata/schemamigrationplan) ·
[MigrationStage](https://developer.apple.com/documentation/swiftdata/migrationstage) ·
[Preserving your app's model data across launches](https://developer.apple.com/documentation/swiftdata/preserving-your-apps-model-data-across-launches) ·
[Syncing model data across a person's devices](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)

**Foundation / Swift** —
[Predicate](https://developer.apple.com/documentation/foundation/predicate) ·
[SortDescriptor](https://developer.apple.com/documentation/foundation/sortdescriptor) ·
[NSPredicate](https://developer.apple.com/documentation/foundation/nspredicate) ·
[NSSortDescriptor](https://developer.apple.com/documentation/foundation/nssortdescriptor) ·
[Handling Cocoa Errors in Swift](https://developer.apple.com/documentation/swift/handling-cocoa-errors-in-swift) ·
[SE-0161 Smart KeyPaths](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0161-key-paths.md)

**Core Data** —
[NSManagedObjectModel](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel) ·
[entityVersionHashesByName](https://developer.apple.com/documentation/coredata/nsmanagedobjectmodel/entityversionhashesbyname) ·
[NSEntityDescription](https://developer.apple.com/documentation/coredata/nsentitydescription) ·
[NSEntityDescription.versionHash](https://developer.apple.com/documentation/coredata/nsentitydescription/versionhash) ·
[NSAttributeDescription](https://developer.apple.com/documentation/coredata/nsattributedescription) ·
[NSFetchRequest](https://developer.apple.com/documentation/coredata/nsfetchrequest) ·
[NSManagedObject.value(forKey:)](https://developer.apple.com/documentation/coredata/nsmanagedobject/value(forkey:)) ·
[NSPersistentCloudKitContainer](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer) ·
[Mirroring a Core Data store with CloudKit](https://developer.apple.com/documentation/coredata/mirroring-a-core-data-store-with-cloudkit) ·
[Creating a Core Data model for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit) ·
[Adopting SwiftData for a Core Data app](https://developer.apple.com/documentation/coredata/adopting-swiftdata-for-a-core-data-app) ·
[Lightweight Migration (archived)](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreDataVersioning/Articles/vmLightweightMigration.html) ·
[Creating the Managed Object Model programmatically (archived, retired)](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreDataUtilityTutorial/Articles/03_createModel.html)

**CloudKit** —
[CKRecord](https://developer.apple.com/documentation/cloudkit/ckrecord) ·
[CKQuery](https://developer.apple.com/documentation/cloudkit/ckquery)

**SQLite** —
[JSON functions](https://www.sqlite.org/json1.html) ·
[Indexes on expressions](https://www.sqlite.org/expridx.html) ·
[Generated columns](https://www.sqlite.org/gencol.html) ·
[Datatypes and sort order](https://www.sqlite.org/datatype3.html) ·
[Implementation limits](https://www.sqlite.org/limits.html) ·
[ALTER TABLE](https://www.sqlite.org/lang_altertable.html)

**GRDB** —
[README](https://github.com/groue/GRDB.swift) ·
[Documentation index](https://github.com/groue/GRDB.swift/tree/master/GRDB/Documentation.docc) ·
[JSON](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/JSON.md) ·
[Migrations](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/Migrations.md) ·
[Query interface](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/QueryInterface.md) ·
[Schema modifications](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/DatabaseSchemaModifications.md) ·
[Schema recommendations](https://github.com/groue/GRDB.swift/blob/master/GRDB/Documentation.docc/DatabaseSchemaRecommendations.md)

**Backends** —
[PostgreSQL: JSON types and jsonb indexing](https://www.postgresql.org/docs/current/datatype-json.html) ·
[Supabase: managing JSON and unstructured data](https://supabase.com/docs/guides/database/json) ·
[Firestore: index types](https://firebase.google.com/docs/firestore/query-data/index-overview)
