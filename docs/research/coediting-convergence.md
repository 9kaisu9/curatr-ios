# Co-editing convergence: how two Accounts agree on a List's contents

**Research note.** Resolves GitHub issue #12.
Date: 2026-08-17.
Scope: v1 Co-editing only. Assumes the two decided constraints below.

---

## Summary — read this first

**The simplest thing that plausibly works: use Firestore, put each Entry in its own document, and write individual Field values with `updateData()`. Do not write a merge algorithm. Do not add a CRDT.**

The reason is narrower and better than "the platform handles it". It is this specific, documented mechanism:

- A Firestore `update` write carries an **`updateMask`** — a list of exactly which field paths the write touches. The server applies only those paths: *"If the mask is set and the document on the server has fields not covered by the mask, they are left unchanged."* ([Firestore REST `Write` reference](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Write))
- Writes to a single document are ordered by the **server**, not the client. Firestore *"commits transactions in order by commit time"* and *"isolates transactions from concurrent operations with a later commit time."* ([Transaction serializability and isolation](https://firebase.google.com/docs/firestore/transaction-data-contention))

Put those together and you get **field-granular last-write-wins, ordered by the server clock, with zero code on your side**. Two people editing different Fields of the same Entry: both edits survive, because the two writes have disjoint masks. Two people editing the same Field: the one the server processes second wins. That is exactly the behaviour requested in the ticket's item 2 — and you get it by *not* implementing it.

Because ordering happens at the server, **there is no clock-skew problem to mitigate in v1.** You never compare two device clocks. You never write a timestamp for merge purposes at all. (Section 3 covers when that stops being true.)

The remaining work is small and is *not* about conflict resolution:

| What must converge | Mechanism | Effort |
|---|---|---|
| Field value of an Entry | `updateData(["fields.rating": 4])` — server-ordered, field-granular | none |
| Adding an Entry | New document, client-generated random ID. Two adds are two different documents — they cannot conflict. | none |
| Deleting an Entry | Soft delete: a `deletedAt` field. Makes delete just another field write. | ~an hour |
| **Reordering Entries** | **Fractional indexing** — a sortable string `position` on each Entry. This is the one real algorithm. | ~half a day, no Swift package exists |
| **Changing the Schema** | **Forbid it concurrently in v1.** Owner-only, additive-only, enforced by a security rule. | ~an hour |

Ranked options with costs are in section 6. The short version: **Firestore is rank 1; a CRDT is rank 5 and is not justified for v1.**

---

## The two constraints that make this easy

Both were already decided. They are doing enormous work, and it is worth being explicit about *why*:

1. **Converging, not real-time.** No live cursors, no keystroke sync. Seconds-to-minutes is fine.
   → You never need to transform one user's in-flight keystroke against another's. That removes Operational Transformation and character-level CRDTs from consideration entirely.

2. **Co-edited Lists require a connection.** Offline editing of a Co-edited List is out of scope.
   → This is the big one. It means **every write goes through the server before it is considered real**, so the server can be the single point that orders writes. The hard problem in collaborative editing is two devices that each accumulated hours of divergent history while offline and must now reconcile without a referee. You have deleted that problem.

Once a referee exists and it sees every write, "how do we agree" reduces to "the referee decides", which is a *much* smaller question than the literature suggests.

> ⚠️ **These constraints are load-bearing.** If either is relaxed later — offline co-editing especially — most of this document's recommendation needs revisiting. Section 6's rank 2 is the designed-in escape hatch.

---

## Vocabulary (skip if you already know these)

- **Converge / convergence** — after everyone stops typing and messages finish flowing, every device shows the same thing. That is the whole goal.
- **Concurrent** — two edits are concurrent if neither happened *after* the other in a way anyone can observe. Not "at literally the same instant" — two edits ten minutes apart are concurrent if neither device had seen the other's change. The formal notion is Lamport's happens-before relation ([Lamport 1978, *Time, Clocks, and the Ordering of Events in a Distributed System*](https://lamport.azurewebsites.net/pubs/time-clocks.pdf)).
- **Last-write-wins (LWW)** — conflict rule: keep the later write, discard the earlier. Simple, and it *loses data* by design. The question is always "does anyone notice?"
- **Granularity** — the size of the thing LWW is applied to. Whole-document LWW means one person's edit clobbers the other's entirely. Field-granular LWW means only genuinely-same-Field edits clobber. Same rule, hugely different user experience.
- **Clock skew** — two phones disagree about what time it is. If you decide "later timestamp wins" using *device* clocks, a phone whose clock is 3 minutes fast wins every argument forever. Fixed by using a **server timestamp** instead.
- **CRDT (Conflict-free Replicated Data Type)** — a data structure with merge rules designed so that merging in any order gives the same answer, with no referee needed. The rigorous solution to offline collaborative editing. Also a substantial dependency.
- **Fractional index** — instead of storing "this Entry is 3rd", store a sortable value between its neighbours' values. Inserting between two Entries means picking a value between theirs, and touching nothing else.

---

## 1. Does the backend just solve this?

Short answer: **Firestore substantially does, for this narrow case. CloudKit gives you the primitive but makes you drive. Supabase gives you nothing and is honest about it.** Details, with the skepticism the ticket asked for.

### 1a. Firestore — yes, for this case, and for a citable reason

What is actually guaranteed:

- **Field-granular application of writes.** The `updateMask` semantics quoted above are from the wire-protocol reference, not a marketing page. The Swift SDK's `updateData()` is the client surface for it: the docs describe it as the way *"to update some fields of a document without overwriting the entire document"* ([Add data to Firestore](https://firebase.google.com/docs/firestore/manage-data/add-data)).
- **Server-side ordering.** Serializable isolation, ordered by commit time ([source](https://firebase.google.com/docs/firestore/transaction-data-contention)).
- **Explicit LWW statement.** Firebase says it in so many words for the queued-write case: *"When the device comes back online, Cloud Firestore synchronizes any local changes made by your app to the Cloud Firestore backend. For multiple changes to the same document, it's last write wins."* ([Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline))
- **Server timestamps as a first-class primitive.** `FieldValue.serverTimestamp()` is a server-side *transform*, not a value the client computes: the wire protocol calls it `REQUEST_TIME` — *"The time at which the server processed the request, with millisecond precision"* ([REST `Write` reference](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Write)). The device clock is never consulted.
- **Two genuinely commutative server-side operations**, which are worth knowing about because they are effectively tiny built-in CRDTs:
  - `arrayUnion()` / `arrayRemove()` — *"`arrayUnion()` adds elements to an array but only elements not already present. `arrayRemove()` removes all instances of each given element."* ([Add data](https://firebase.google.com/docs/firestore/manage-data/add-data))
  - `increment()` — adds a delta server-side rather than writing an absolute value, so two concurrent increments both count.

**Where to be skeptical:**

- **Firestore's LWW is per *document*, and the granularity is whatever you make it.** If you store a whole List (Schema + all Entries) in one document and write it with `setData()`, you get *whole-document clobbering* and one user will lose everything they typed. Firestore's good behaviour is a consequence of a **data-model decision you have to make**: one document per Entry, and write Fields as individual field paths. Get the shape wrong and the platform will not save you.
- **Offline persistence is on by default on iOS** — *"For Android and Apple platforms, offline persistence is enabled by default"* ([source](https://firebase.google.com/docs/firestore/manage-data/enable-offline)). This is worth flagging: even though your v1 rule is "Co-edited Lists require a connection", the SDK will happily accept and queue writes while offline and flush them later. **The SDK does not enforce your constraint.** You must enforce it in your own UI (check connectivity, refuse the edit) or you will silently get the offline case you scoped out.
- **Per-document write rate.** There is no single published number; Firebase says *"The exact maximum rate that an app can update a single document depends highly on the workload"* ([Best practices](https://firebase.google.com/docs/firestore/best-practices)). Irrelevant for two people editing restaurants; relevant only as another reason not to funnel a whole List through one document.
- **Hard limits:** max document size 1 MiB, and max 500 field transformations per commit ([Firestore quotas](https://firebase.google.com/docs/firestore/quotas)). Again: reasons the one-document-per-List shape is wrong.
- **`updateData()` fails if the document does not exist.** This is the delete-vs-edit race (section 4c). `setData(merge: true)` instead *"Update[s] one field, creating the document if it does not exist"* ([Add data](https://firebase.google.com/docs/firestore/manage-data/add-data)) — which will silently resurrect a deleted Entry. You must pick deliberately.

### 1b. Supabase — no, and its docs do not claim otherwise

Supabase Realtime is **a transport, not a merge engine.** It is three things: Broadcast, Presence, and Postgres Changes ([Realtime Architecture](https://supabase.com/docs/guides/realtime/architecture)). Postgres Changes streams row-level INSERT/UPDATE/DELETE events to subscribed clients ([Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes)). None of it merges anything.

Conflict resolution on Supabase is **whatever SQL you write.** Postgres gives you transactions, row locks, and `UPDATE table SET one_column = ...` — which, note, is itself field-granular by nature. So you can reproduce the Firestore behaviour, but as SQL you author and maintain rather than as a client-SDK call.

Skeptical notes:

- **Delivery guarantees are not stated.** The Realtime docs describe ordering (*changes are processed on a single thread to preserve their order*) but publish no at-least-once/at-most-once guarantee and no recovery story for missed messages. Client-sent Broadcast messages are not persisted at all; database-sourced Broadcast messages land in `realtime.messages` and are *"deleted after 3 days"* ([Broadcast](https://supabase.com/docs/guides/realtime/broadcast)). **Practical consequence: you cannot treat the realtime stream as your source of truth. It is a hint to go re-read the table.** That is fine, but it is code you write.
- **RLS is not applied to DELETE events** — *"RLS policies are not applied to `DELETE` statements, because there is no way for Postgres to verify that a user has access to a deleted record"* ([Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes)). A privacy footgun for Co-edited Lists specifically.
- Presence *is* backed by a CRDT, but that is for online-user state only, not your data ([Realtime Architecture](https://supabase.com/docs/guides/realtime/architecture)).
- Server timestamps are available and correct: Postgres `now()` / `transaction_timestamp()` return the transaction start time server-side, and `clock_timestamp()` the actual current time ([PostgreSQL date/time functions](https://www.postgresql.org/docs/current/functions-datetime.html)). No device clocks involved.

The Swift SDK is healthy — `supabase-swift`, v2.55.1 (Aug 2026), actively pushed ([GitHub](https://github.com/supabase/supabase-swift)). This is a perfectly reasonable backend; it just does less of this particular job for you.

### 1c. CloudKit — it has the right primitive, but you drive, and it constrains your product

CloudKit is the most interesting "no" here, because it has a save policy that is *exactly* field-granular LWW:

- **`.changedKeys`** — *"A policy that instructs CloudKit to save only the fields of a record that contain changes. This policy doesn't compare record change tags."* ([`RecordSavePolicy.changedKeys`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/changedkeys))
- **`.ifServerRecordUnchanged`** (the default) — optimistic concurrency via a change tag. *"If the server record contains a newer change tag, CloudKit doesn't save the record and reports a [`serverRecordChanged`] error."* ([docs](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/ifserverrecordunchanged))
- **`.allKeys`** — *"causes CloudKit to overwrite any existing values on the server"* ([docs](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/allkeys)). Whole-record clobbering; avoid.
- The default behaviour is stated plainly: *"By default, the operation reports an error when there's a newer version on the server."* ([`CKModifyRecordsOperation`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation))
- When you hit that error you get a **3-way merge kit**: CloudKit provides *"three copies of the record in this error's [userInfo] dictionary"* — the client record, the server record, and the ancestor — and *"your app needs to merge all changes into the record for the [server record] key and attempt a new save"* ([`serverRecordChanged`](https://developer.apple.com/documentation/cloudkit/ckerror/code/serverrecordchanged)).

**This is the passage that settles "does the platform handle it".** Apple's own sync engine, `CKSyncEngine`, says of itself:

> *"[`CKSyncEngine`] does **not** handle errors that require application-specific logic. For example, if you try to save a record and get a [`serverRecordChanged`], you need to handle that error yourself."*
> — [`CKSyncEngine`](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5)

`CKSyncEngine` automates scheduling, batching (250 records per request), subscriptions and retry of transient errors. It does not automate conflict resolution. It also requires you to **persist its opaque sync state to disk yourself across launches**, which is a real source of bugs.

The higher-level option, `NSPersistentCloudKitContainer`, *does* resolve automatically — Apple: *"Conflict resolution is implemented automatically by NSPersistentCloudKitContainer using a last writer wins merge policy."* But the same talk immediately warns: *"I need to be very clear here, collaboration is not conflict resolution."* ([WWDC19 session 202, *Using Core Data With CloudKit*](https://developer.apple.com/videos/play/wwdc2019/202/))

**Product constraints that probably rule CloudKit out for Stelli regardless:**

- **Every participant must have an iCloud account.** *"CloudKit limits the number of participants in a share to 100, and each participant must have an active iCloud account."* ([`CKShare`](https://developer.apple.com/documentation/cloudkit/ckshare)) Stelli's `CONTEXT.md` defines an **Account** as a Stelli identity — coupling that to iCloud is a significant product decision, and forecloses Android/web later.
- **A record can be in only one share.** *"A record can take part in only a single share... If a record is participating in another share, any attempt to save the share fails."* ([`CKShare`](https://developer.apple.com/documentation/cloudkit/ckshare))
- **Stelli already needs a server.** `CONTEXT.md` says Entitlement is *"Authoritative on the server, never on the device."* You are running a backend regardless — so CloudKit's main selling point (no backend) does not apply, while its costs still do.

**Verdict on item 1:** "the platform handles it" is a comforting answer for CloudKit and a false one for Supabase. For **Firestore it is genuinely true for this narrow case**, but only because of a specific documented mechanism (`updateMask` + server-side commit ordering) and only if you choose the right document shape. Trust the mechanism, not the slogan.

---

## 2. Field-granular last-write-wins: is it enough for a list of restaurants?

**Yes. Comfortably.** Here is the honest accounting.

### What you get

Two Accounts edit the same restaurant Entry. Alice fixes the `name` typo; Bob sets `rating` to 4. Two writes, disjoint `updateMask`s, both survive. Neither user sees anything unusual. This is the overwhelmingly common case and it is handled perfectly.

### What it loses

LWW discards data by construction. Precisely one thing is lost: **when two people write the *same* Field of the *same* Entry within the sync window, the earlier value vanishes with no trace and no notification.**

Sub-cases, ranked by how much a real user would care:

| Case | What happens | Would a user notice? |
|---|---|---|
| Different Fields, same Entry | Both survive | No — nothing to notice |
| Same **Boolean / Single-Select / Number Range / Date** Field | Later value wins | Rarely, and it is *correct* — for "rating: 3 vs 4", picking one is the only sane answer. Merging would be nonsense. |
| Same **Multi-Select** Field | Later set wins wholesale; one person's added tag disappears | Occasionally. **Mitigable for free** with `arrayUnion()`/`arrayRemove()`, which are commutative — see below. |
| Same **Text** Field, both typing prose | Later text wins; the other person's paragraph is gone | **This is the one that stings.** A long "notes" field is the realistic loss case. |
| Same **Media / Location** Field | Later wins | Rarely — these are set-once in practice |

### Why it is still fine for v1

1. **The workload is not adversarial.** Two friends logging restaurants are almost never editing the same Field of the same Entry in the same 30 seconds. Concurrency of this kind requires coordination to *produce*, not to avoid.
2. **The connection requirement collapses the window.** Because every write goes to the server immediately and listeners push it back within seconds, the window in which a conflict can even form is *seconds*, not the hours you would get with offline editing. Most of the theoretical loss cases are unreachable in practice.
3. **For most of Stelli's Field Types, LWW is not a compromise — it is the right answer.** Averaging two ratings, or unioning two dates, would be worse than picking one.
4. **Figma shipped on this reasoning.** Their engineering write-up is explicit that they deliberately chose *"simple algorithms that are easy to understand and implement"* over the rigorous alternative, accepting known merge anomalies because they are rare and users can fix them by hand ([Figma, *Realtime Editing of Ordered Sequences*](https://www.figma.com/blog/realtime-editing-of-ordered-sequences/)). Restaurant lists are a far softer target than a design tool.

### Free upgrades worth taking

- **Multi-Select Fields: use `arrayUnion()` / `arrayRemove()`, not whole-array writes.** Adding "vegan" and adding "cheap" concurrently then both stick, because these are server-side set operations rather than value overwrites ([Add data](https://firebase.google.com/docs/firestore/manage-data/add-data)). One line of code, removes an entire class of loss. **Take this.**
- **Long Text Fields: reduce the exposure rather than solve it.** Options, cheapest first: (a) accept it; (b) show a live "Bob is editing this Entry" hint using Firestore presence or Supabase Presence, which does not prevent loss but makes it socially unlikely; (c) if a Text Field is genuinely append-shaped — "notes people add over time" — model it as an **array of authored notes** with `arrayUnion()` rather than one shared string, which makes it conflict-free by construction.

  (c) is Apple's own advice, from the WWDC19 talk: *"The first thing to do is to stop creating collisions on flat values... if we break it up as a relationship, multiple devices can contribute contributions to the content field all by themselves."* ([WWDC19 session 202](https://developer.apple.com/videos/play/wwdc2019/202/)) **Changing the shape of the data is almost always cheaper than changing the merge algorithm.** That idea is the most portable thing in this document.

### The clock-skew problem, and why you do not have it

The classic failure of naive LWW: each client stamps its write with `Date()` and the server keeps the higher stamp. A device whose clock is minutes fast then wins every conflict indefinitely, including against edits made long after it — and a device whose clock is slow can never win at all. Users cannot diagnose it and you cannot reproduce it.

The standard mitigations, in order of what applies to you:

1. **Never send a client timestamp for ordering purposes — let the server order the writes.** This is Firestore's default behaviour, per the commit-time ordering above. **This is what you should do, and it requires no code.**
2. **If you must store a timestamp, make the server produce it.** `FieldValue.serverTimestamp()` (`REQUEST_TIME` — *"the time at which the server processed the request"*, [REST reference](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Write)) or Postgres `now()` / `clock_timestamp()` ([PostgreSQL docs](https://www.postgresql.org/docs/current/functions-datetime.html)). Both are evaluated server-side; the device clock is never read.
3. **Add a deterministic tiebreaker** for stamps that land in the same millisecond — compare Account IDs. Arbitrary, but *consistently* arbitrary, which is what convergence requires. This is standard practice; Evan Wallace's CRDT write-up describes exactly this pattern: last-writer-wins *"with the identifier of the peer that originally did the write as a tie-breaker"* ([Made by Evan, *CRDT: Fractional Indexing*](https://madebyevan.com/algos/crdt-fractional-indexing/)).
4. **Hybrid Logical Clocks** — timestamps that combine wall-clock time with a causality counter, so they read like real times but never violate happens-before ([Kulkarni et al., *Logical Physical Clocks and Consistent Snapshotting in Globally Distributed Databases*](https://cse.buffalo.edu/tech-reports/2014-04.pdf)). **You do not need this.** It exists for the offline/multi-master case you have scoped out. Noted so you recognise it if it comes up.

**Bottom line: with a server in the path, clock skew is a non-issue. It becomes an issue the moment offline co-editing is allowed** — which is precisely why that constraint is worth defending.

---

## 3. CRDTs — the rigorous answer, and why not yet

### What they would buy you

A CRDT lets two replicas merge in any order and reach the same state with **no server refereeing**. That is a genuinely stronger guarantee than anything in section 1, and it is the correct architecture for offline collaborative editing.

Automerge's semantics for the case you care about are more nuanced than LWW: it uses *"a combination of LWW (last writer wins) and multi-value register"* — reading a key gives LWW, but `getConflicts()` **exposes the values that lost**, so you can show the user "Alice said 4, Bob said 3" instead of silently discarding one. Crucially, its winner is chosen by **operation ID, not wall-clock time**: *"Automerge picks one of the concurrently written values as the 'winner', and it ensures that this winner is the same on all nodes."* For lists, *"Automerge preserves all the insertions and deletions"* ([Automerge — Conflicts](https://automerge.org/docs/reference/documents/conflicts/)).

That is a real improvement over blind LWW. It is also solving a problem v1 does not have.

### Swift-usable options, assessed

| Library | Latest | Status | Binary artifact | Assessment |
|---|---|---|---|---|
| [**automerge-swift**](https://github.com/automerge/automerge-swift) | 0.7.2 (Dec 2025) | Actively maintained (pushed Apr 2026), MIT, ~321 stars, iOS 13+, SwiftPM. **Still pre-1.0.** | `automergeFFI.xcframework.zip` **54.3 MB**; single-arch static lib **15.6 MB** | The only serious option. Rust core via UniFFI bindings. |
| [**automerge-repo-swift**](https://github.com/automerge/automerge-repo-swift) | **no tagged release** | README: *"the API is far from stable"* and *"WARNING: This package does NOT yet have a release tagged."* | — | This is the networking/storage layer — i.e. the part that would actually save you work. It is not ready. |
| [**loro-swift**](https://github.com/loro-dev/loro-swift) | 1.13.3 (Jul 2026) | README: *"This repository contains **experimental** Swift bindings for Loro CRDT."* ~40 stars. | `loroFFI.xcframework.zip` **124.6 MB** | Core [Loro](https://github.com/loro-dev/loro) is 1.0 and impressive (movable list, movable tree — directly relevant to reordering). The **Swift** bindings are self-described as experimental. |
| [**yswift**](https://github.com/y-crdt/yswift) | 0.2.1 (Apr 2024) | **Stalled.** Last push Jul 2024. README: *"This repository is WIP (Work In Progress). Not all features and capabilities from Yrs or Yjs are exposed at this time."* | — | Do not build on this. |
| **Yjs** | — | JS-first. Would require embedding a JS runtime or using `y-crdt`/Yrs via your own FFI. | — | Not a realistic iOS path. |

### The judgement

**A CRDT is not justified for Stelli v1. It is importing a hard dependency to solve a problem the two constraints have already removed.** Reasons, in order of weight:

1. **It solves the offline-divergence problem, which is explicitly out of scope.** With a mandatory connection and a server ordering writes, you get convergence from the server. The CRDT's guarantee is real but currently redundant.
2. **The learning curve lands on the worst possible person.** For a first-time Swift developer at 2–3 h/day, this is not one new thing — it is four simultaneously: Swift itself; a non-obvious document/change/merge programming model; binary XCFramework dependency management in SwiftPM; and debugging merge behaviour, where bugs surface as *"the data is subtly wrong on one device"* rather than as a crash. Automerge is not badly documented; it is just genuinely more concepts than `updateData(["fields.rating": 4])`.
3. **You would still have to build the transport.** A CRDT produces binary change blobs. Something must move them between devices, store them, and compact them. That is `automerge-repo-swift`'s job — the package with no tagged release and an API that is *"far from stable"*. So you would get the hard part of the dependency without the part that saves work.
4. **Every Swift binding is pre-1.0 or experimental.** automerge-swift at 0.7.2, loro-swift explicitly experimental, yswift stalled. The Rust cores are mature; the Swift surfaces are not equally so.
5. **Binary size is real but not the decisive argument.** The published artifacts (54 MB / 124 MB) are multi-architecture, unstripped archives — **they are not the app-size delta.** The linked, stripped, single-architecture contribution will be materially smaller. I could not verify the actual delta; see "what I could not verify". Treat size as a secondary concern behind items 1–4.

**When to revisit:** if offline editing of Co-edited Lists comes into scope. At that point the calculus genuinely flips and **automerge-swift is the option to reach for.** Section 6 rank 2 describes how to keep that door open cheaply.

---

## 4. What actually needs to converge

Field-value editing is the case everyone thinks about and the easiest one. The other four are where the real design decisions are.

### 4a. Adding Entries — free, if you generate IDs on the client

Two people add a restaurant at the same time. If each new Entry is a **new document with a client-generated random ID**, the two writes touch different documents and **cannot conflict**. Both appear. Nothing to resolve.

Firestore hands you this: *"Cloud Firestore allocates document IDs using a scatter algorithm. You should not encounter hotspotting on writes if you create new documents using automatic document IDs."* ([Best practices](https://firebase.google.com/docs/firestore/best-practices))

Two things to *avoid*:

- **Do not use sequential or monotonically increasing IDs.** They both collide and cause hotspotting (same source).
- **Do not store Entries as an array inside the List document.** Then every add is a write to one shared document: you inherit the 1 MiB document limit, write contention, and — if you write the array wholesale rather than via `arrayUnion()` — lost adds. **One document per Entry, in a subcollection of the List.**

The only residual duplicate case is two people adding *the same restaurant* independently. That is not a convergence bug; both Entries genuinely exist. Handle it in the UI (a soft "looks like a duplicate" nudge) or not at all.

### 4b. Deleting Entries — decide the delete-vs-edit race deliberately

Alice deletes an Entry while Bob edits one of its Fields. Two coherent answers exist, and you must pick one, because the platform's default picks for you *by accident*:

- **Hard delete** (`deleteDocument()`). Bob's in-flight `updateData()` then fails, because Firestore's `update` carries an "exists" precondition — the docs' own error path comments *"The document probably doesn't exist"* ([Add data](https://firebase.google.com/docs/firestore/manage-data/add-data)); the precondition itself is `currentDocument` in the wire protocol ([REST `Write`](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Write)). You must catch that and show something honest ("this entry was deleted"). If you instead reach for `setData(merge: true)` — which *"Update[s] one field, creating the document if it does not exist"* ([Add data](https://firebase.google.com/docs/firestore/manage-data/add-data)) — Bob **silently resurrects a deleted Entry as a fragment containing only the field he touched.** This is a real and confusing bug, and it is the default outcome of the more forgiving-looking API. Know which one you are calling.

- **Soft delete** (a `deletedAt` server timestamp field, filtered out of queries). **Recommended for v1.** It makes deletion just another field write, so it flows through the exact same field-granular LWW path as everything else — no special case, no precondition failures, no resurrection. It also makes undo trivial and gives you a grace period before a background job reclaims the space. Cost: one field, one query filter, one cleanup job later.

  Note the semantics: delete-vs-edit under soft delete resolves to **delete wins** (the Entry is hidden, Bob's edit is preserved underneath and reappears if undeleted). That is a defensible and explainable rule. Just make it a decision rather than an accident.

### 4c. Reordering Entries — the one genuinely hard case, solved by fractional indexing

**Why the obvious approach fails.** If each Entry stores an integer position (0, 1, 2, 3…), then moving one Entry means **rewriting the position of every Entry after it**. Two people reordering concurrently produce two overlapping storms of writes, and the merged result is not merely wrong — it is scrambled, with duplicate and missing positions. This is the classic hard case the ticket refers to.

**Fractional indexing.** Each Entry stores a `position` value chosen to sit *between* its two neighbours. Moving an Entry rewrites **exactly one field on exactly one document** — which drops it straight back into the field-granular LWW machinery from section 2.

Figma's description, the canonical primary source:

> *"To insert between two objects, the index for the new object is set to the average index of the two objects on either side"* — with every index a fraction strictly between 0 and 1, *"which ensures they can always generate an index before or after an existing index by averaging with 0 or 1."*
> — [Figma, *Realtime Editing of Ordered Sequences*](https://www.figma.com/blog/realtime-editing-of-ordered-sequences/)

Critically, you cannot use a `Double` — repeated halving exhausts 64-bit float precision after ~50 operations. Real implementations use **arbitrary-precision fractions encoded as sortable strings**, so that ordinary lexicographic string sort gives you the list order. Figma uses base-95 strings; the widely-used JS implementation uses base-62 (`generateKeyBetween(null, null) → "a0"`, then `"a1"`, `"a2"`, and `"a1V"` between `"a1"` and `"a2"`) ([rocicorp/fractional-indexing](https://github.com/rocicorp/fractional-indexing), based on [David Greenspan, *Implementing Fractional Indexing*](https://observablehq.com/@dgreensp/implementing-fractional-indexing)).

**Known limitations, all acceptable here:**

- **Concurrent moves to the same slot can produce identical positions.** Fix: sort by `(position, entryID)` so the Entry ID is a deterministic tiebreaker; optionally append a small random suffix when generating a key. Evan Wallace: *"To prevent two peers from generating the same fraction (with high probability), add a random offset to the end of the fraction during each insert operation"*, with *"object id as a tie-breaker"* ([Made by Evan](https://madebyevan.com/algos/crdt-fractional-indexing/)).
- **Interleaving on concurrent bulk insert.** If Alice inserts `a, b, c` at a position while Bob inserts `x, y, z` at the same position, you can get `a, x, b, y, c, z`. Figma accepts this: *"Interleaving concurrently inserted elements in a design is usually fine."* For a restaurants List where Entries are added one at a time, this is close to unreachable. The general phenomenon is characterised in [Kleppmann, Gomes, Mulligan & Beresford, *Interleaving anomalies in collaborative text editors* (PaPoC 2019)](https://martin.kleppmann.com/papers/interleaving-papoc19.pdf) — worth knowing exists; **note that it affects CRDTs too**, so this is not a reason to prefer one.
- **Keys grow.** Repeated insertion at the same spot lengthens the strings. Figma: *"The number of reordering operations is bounded by user activity in practice, and normal usage patterns never generate prohibitively-large index lengths."*

**Implementation cost.** ⚠️ **There is no Swift package for this.** A GitHub search for `fractional indexing language:swift` returns **zero repositories** (checked 2026-08-17). You port `generateKeyBetween` from the JS reference implementation — on the order of 100–150 lines of Swift, pure and side-effect-free, and therefore very easy to unit-test. **This is the single largest genuinely-new piece of work in the recommendation, and it is still small.** It is also a good first Swift task precisely because it is pure logic with no async, no UI, and no networking.

**Cheaper alternative if reordering is not v1-critical:** don't support manual reordering at all. Sort Entries by a Field (name, date added, rating). Then ordering is derived, not stored, and converges automatically because it is a function of already-converging data. **If reordering can be cut from v1, cut it** — it removes the only real algorithm from the plan.

### 4d. Changing the Schema — forbid concurrent Schema edits in v1

**Recommendation: yes, forbid it. The evidence supports this clearly.**

The Schema is the *type definition* for every Entry in the List. Concurrent Schema changes are categorically harder than concurrent value changes, for three reasons:

1. **Schema changes invalidate existing data, and no merge function can fix that.** Alice changes the "Price" Field from Number Range to Single-Select. Bob, concurrently, sets Price = 25 on an Entry. Whichever Schema wins, Bob's value may now be of the wrong type. This is not a conflict *between two Schema edits* — it is a conflict between a Schema edit and every concurrent and pre-existing Entry value. A merge rule that operates on the Schema alone cannot see it.
2. **A CRDT does not rescue you.** Automerge would resolve the concurrent Schema write by picking a deterministic winner ([Automerge conflicts](https://automerge.org/docs/reference/documents/conflicts/)) — which means one person's Field-type change is silently discarded while Entry values written against it survive as mistyped data. **Deterministic is not the same as correct.** The rigorous tool does not make an under-specified operation well-specified.
3. **It is the canonical "collision on a flat value".** Apple's guidance is to restructure so those collisions do not arise: *"stop creating collisions on flat values"* ([WWDC19 session 202](https://developer.apple.com/videos/play/wwdc2019/202/)). For a Schema, the restructuring that avoids the collision is *not letting two people change it at once*.

**What to do instead in v1 — three restrictions, all cheap:**

- **Owner-only.** Only the Account that owns the List may edit its Schema. `CONTEXT.md` already establishes that *"A List is owned by exactly one Account"*, so this needs no new concept. Enforce it in a Firestore security rule, not just the UI.
- **Additive and non-destructive only.** Permit: add a Field; rename a Field. Forbid: delete a Field; change a Field's Field Type. Additive changes are safe against concurrent Entry edits because existing Entries are simply missing the new Field — which they are already allowed to be (`CONTEXT.md`: an Entry holds *"a value for some or all of its Schema's Fields"*). **This is the important one: additive-only makes Schema change harmless without any coordination at all.**
- **Enforce it in security rules.** Firestore rules can freeze or constrain a field by comparing the incoming write to the stored value — the documented pattern is `request.resource.data.name == resource.data.name` ([Firestore security rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)). Rules run server-side, so this holds even against a buggy or stale client.

If a destructive Schema change is ever needed, do it as an explicit, owner-initiated, transactional migration with the List briefly locked — an operation with a progress indicator, not a silent merge.

---

## 5. Recommended v1 design, concretely

Assuming Firestore (rank 1 below):

```
lists/{listID}
    ownerAccountID   : string
    editorAccountIDs : [string]           // who may co-edit
    schema           : { fields: [...] }  // owner-only, additive-only, rule-enforced
    updatedAt        : serverTimestamp

  lists/{listID}/entries/{entryID}        // one document per Entry, random ID
      fields    : { <fieldID>: <value> }  // write via field paths: "fields.rating"
      position  : string                  // fractional index, sorts lexicographically
      deletedAt : serverTimestamp | null  // soft delete
      updatedAt : serverTimestamp         // for display only, NOT for merging
```

Rules of thumb that make the whole thing work:

1. **Never `setData()` a whole Entry after the initial create.** Always `updateData(["fields.rating": 4])`. The field path *is* the conflict-resolution mechanism.
2. **Multi-Select Fields use `arrayUnion()` / `arrayRemove()`**, never a whole-array write.
3. **Never compare timestamps to decide a merge.** `updatedAt` is for showing "edited 2 min ago". The server's write ordering decides who wins.
4. **Reordering writes only `position`, on only the moved Entry.**
5. **Enforce the connection requirement in your own UI.** Firestore's offline persistence is on by default and will happily queue writes; your v1 constraint is a product rule the SDK does not know about.
6. **Security rules enforce membership and the Schema restrictions.** Client-side checks are a UX nicety, not a guarantee.

---

## 6. Ranked recommendation, by cost to implement

### 🥇 Rank 1 — Server-ordered, field-granular writes on Firestore *(recommended)*

**Cost: lowest.** No merge code. The only real algorithm is fractional indexing (~150 lines, pure, testable), and even that is optional if you drop manual reordering from v1.

Field-granular LWW comes from `updateMask` + server commit ordering — both documented, neither requiring code from you. Adds are conflict-free by construction. Deletes are soft. Schema is owner-only and additive-only. Multi-Select gets `arrayUnion` for free.

**Take this one.** It is boring, well-trodden, and — importantly — it is boring *for a citable reason* rather than by hopeful assumption.

*Risks:* you must get the document shape right (one doc per Entry); you must enforce the connection rule yourself; you must decide the delete-vs-edit race deliberately.

---

### 🥈 Rank 2 — Rank 1, plus a per-Field `updatedAt` map *(cheap insurance)*

**Cost: low — perhaps a day on top of rank 1.**

Store `fieldUpdatedAt: { <fieldID>: serverTimestamp }` alongside values, written in the same `updateData()` call.

You do **not** use this for merging in v1 — the server still decides. What it buys you:

- **"Bob changed the rating 2 minutes ago"** in the UI, which makes LWW's data loss *visible* instead of silent. This is a genuine UX improvement for the one case that stings.
- **The migration path to offline co-editing.** If that constraint is ever relaxed, you already have server-stamped per-Field times and can switch to explicit client-side LWW merging without a data migration.

Watch the cost: each `serverTimestamp()` is a field transform, and there is a documented cap of 500 transforms per commit ([Firestore quotas](https://firebase.google.com/docs/firestore/quotas)). Irrelevant for per-Entry writes; relevant if you ever bulk-update.

**If you want one hedge against the future, this is the one to buy.**

---

### 🥉 Rank 3 — The same design on Supabase / Postgres

**Cost: moderate. Meaningfully more than rank 1, for equivalent behaviour.**

Everything above is achievable: `UPDATE entries SET rating = $1 WHERE id = $2` is field-granular; `now()` is a server timestamp; `text` positions sort lexicographically; RLS enforces membership.

But you write and maintain more yourself: the realtime stream has **no published delivery guarantee**, so you need a reconcile-on-reconnect path that re-reads state rather than trusting the stream ([Broadcast](https://supabase.com/docs/guides/realtime/broadcast), [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes)); RLS-on-DELETE has a documented gap; and you own the schema migrations.

**Choose this if you want Postgres and SQL for reasons beyond co-editing** — it is a good backend. It is not the cheaper path to *this* feature.

---

### Rank 4 — CloudKit with `CKSyncEngine` and `.changedKeys`

**Cost: high, and it constrains the product.**

The `.changedKeys` save policy is genuinely the right primitive and gives field-granular LWW. But `CKSyncEngine` explicitly does not resolve conflicts for you (*"you need to handle that error yourself"*), you must persist its opaque sync state across launches, and `CKShare` requires **every participant to hold an active iCloud account** with a 100-participant cap and one-share-per-record.

Since Stelli already needs a server for Entitlements, CloudKit's headline benefit does not apply while its costs do. It also forecloses non-Apple platforms.

**Only choose this if "iCloud-only, Apple-only, no backend for List data" is a deliberate product position.**

---

### Rank 5 — A CRDT (automerge-swift)

**Cost: highest, by a wide margin. Not recommended for v1.**

It is the rigorous answer and it does more than LWW — multi-value registers let you *surface* conflicts rather than silently drop them. But with a mandatory connection and a server ordering writes, its central guarantee is redundant, while its costs are not: a pre-1.0 Swift binding, a networking layer (`automerge-repo-swift`) with no tagged release and an API *"far from stable"*, a substantial new mental model, and a debugging experience where mistakes appear as quietly-wrong data. For a first-time Swift developer at 2–3 h/day, this is the wrong place to spend the budget.

**Revisit if and only if offline editing of Co-edited Lists comes into scope.** Then automerge-swift is the option to reach for, and rank 2's per-Field timestamps are the bridge.

---

## What I could not verify

Stated plainly, because these are the places where I am reasoning rather than quoting.

1. **No Firebase document says in one sentence "two concurrent updates to disjoint field paths both survive."** That is my **inference** from two things Firebase *does* state explicitly: `updateMask` semantics (*"if the mask is set and the document on the server has fields not covered by the mask, they are left unchanged"*) and commit-time ordering of writes. The inference is direct and I am confident in it — but it is an inference, and it is the foundation of the rank-1 recommendation. **Worth a 30-minute empirical test before committing:** two simulators, two `updateData()` calls to different fields of one Entry, confirm both survive; then same field, confirm the later one wins.

2. **Actual app-binary-size impact of automerge-swift / loro-swift is unverified.** I report the published release-artifact sizes (54.3 MB and 124.6 MB XCFramework zips; 15.6 MB single-arch static lib for Automerge). These are multi-architecture, unstripped archives and **are not the shipped app-size delta**, which after linking, dead-stripping and App Store thinning will be substantially smaller. I did not build a test app to measure it. Do not use these numbers as the reason to reject a CRDT — items 1–4 of section 3 are the real reasons.

3. **`CKSyncEngine`'s behaviour was read from documentation, not exercised.** In particular I did not verify how the shared database plus `.changedKeys` interact in practice, and CloudKit sharing has a long-standing reputation for surprises that documentation does not capture.

4. **Supabase Realtime's delivery guarantees are absent from the docs rather than documented as weak.** I could not find a statement either way. I have characterised this as "no published guarantee", which is accurate; it is not the same as a proven at-most-once delivery.

5. **Firestore's real per-document sustained write rate is not published** — Firebase says only that it *"depends highly on the workload"*. Not a constraint at Stelli's scale, but I cannot give a number.

6. **I did not benchmark Firestore listener propagation latency.** The "seconds" claim in the constraints is a product target I am accepting, not a figure I measured.

7. **`NSPersistentCloudKitContainer`'s "to-one relationships are last-writer-wins, to-many are merged"** appears in developer discussion but I did **not** find it in Apple's API reference. The "last writer wins merge policy" statement itself *is* first-party (WWDC19 session 202). Treat the relationship-specific detail as unconfirmed. It does not affect the recommendation.

8. **No Swift fractional-indexing package exists**, per a GitHub search for `fractional indexing language:swift` returning zero repositories on 2026-08-17. I cannot prove a negative beyond that search — there may be one under a different name, or vendored inside a larger library. Worth five minutes of looking before writing your own.

---

## Sources

**Firestore**
- [Add data to Cloud Firestore](https://firebase.google.com/docs/firestore/manage-data/add-data) — `update()` field semantics, `setData(merge:)`, `arrayUnion`/`arrayRemove`, `increment`, server timestamp
- [Firestore REST API — `Write` reference](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Write) — `updateMask`, `currentDocument`, `REQUEST_TIME`, field transforms
- [Transaction serializability and isolation](https://firebase.google.com/docs/firestore/transaction-data-contention) — commit-time ordering, serializable isolation
- [Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline) — persistence on by default on Apple platforms; "last write wins"
- [Best practices](https://firebase.google.com/docs/firestore/best-practices) — hotspotting, scatter-algorithm document IDs, 500/50/5, per-document write rate
- [Firestore quotas and limits](https://firebase.google.com/docs/firestore/quotas) — 1 MiB documents, 500 field transformations per commit
- [Security rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions) — `request.resource.data` vs `resource.data`, freezing a field
- [firebase-ios-sdk releases](https://github.com/firebase/firebase-ios-sdk/releases) — v12.17.0, Jul 2026

**Supabase / PostgreSQL**
- [Realtime Architecture](https://supabase.com/docs/guides/realtime/architecture) — Broadcast / Presence / Postgres Changes; Presence CRDT
- [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes) — payloads, `replica identity full`, RLS-not-applied-to-DELETE, throughput
- [Broadcast](https://supabase.com/docs/guides/realtime/broadcast) — persistence, 3-day retention, replay
- [PostgreSQL date/time functions](https://www.postgresql.org/docs/current/functions-datetime.html) — `now()`, `transaction_timestamp()`, `clock_timestamp()`
- [supabase-swift](https://github.com/supabase/supabase-swift) — v2.55.1, Aug 2026

**CloudKit**
- [`CKModifyRecordsOperation`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation) — save policy, default conflict behaviour
- [`RecordSavePolicy.changedKeys`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/changedkeys) · [`.ifServerRecordUnchanged`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/ifserverrecordunchanged) · [`.allKeys`](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/allkeys)
- [`CKError.Code.serverRecordChanged`](https://developer.apple.com/documentation/cloudkit/ckerror/code/serverrecordchanged) — three-copy merge kit
- [`CKSyncEngine`](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5) — what it automates; explicitly not conflict resolution
- [`CKShare`](https://developer.apple.com/documentation/cloudkit/ckshare) — iCloud account requirement, 100 participants, one share per record
- [WWDC19 session 202, *Using Core Data With CloudKit*](https://developer.apple.com/videos/play/wwdc2019/202/) — "last writer wins merge policy"; "collaboration is not conflict resolution"; "stop creating collisions on flat values"

**CRDTs**
- [Automerge](https://automerge.org/) · [Automerge — Conflicts](https://automerge.org/docs/reference/documents/conflicts/) — LWW + multi-value register, operation-ID winners, list preservation
- [automerge-swift](https://github.com/automerge/automerge-swift) · [releases](https://github.com/automerge/automerge-swift/releases) — 0.7.2, iOS 13+, artifact sizes
- [automerge-repo-swift](https://github.com/automerge/automerge-repo-swift) — "API is far from stable"; no tagged release
- [Loro](https://github.com/loro-dev/loro) · [loro-swift](https://github.com/loro-dev/loro-swift) — "experimental Swift bindings"
- [y-crdt/yswift](https://github.com/y-crdt/yswift) — WIP; last release Apr 2024

**Ordering and time**
- [Figma, *Realtime Editing of Ordered Sequences*](https://www.figma.com/blog/realtime-editing-of-ordered-sequences/) — fractional indexing in production, trade-offs accepted
- [Evan Wallace, *CRDT: Fractional Indexing*](https://madebyevan.com/algos/crdt-fractional-indexing/) — random offsets, ID tiebreakers
- [David Greenspan, *Implementing Fractional Indexing*](https://observablehq.com/@dgreensp/implementing-fractional-indexing) — the algorithm
- [rocicorp/fractional-indexing](https://github.com/rocicorp/fractional-indexing) — reference implementation to port
- [Kleppmann, Gomes, Mulligan & Beresford, *Interleaving anomalies in collaborative text editors*, PaPoC 2019](https://martin.kleppmann.com/papers/interleaving-papoc19.pdf)
- [Lamport, *Time, Clocks, and the Ordering of Events in a Distributed System*, 1978](https://lamport.azurewebsites.net/pubs/time-clocks.pdf)
- [Kulkarni et al., *Logical Physical Clocks* (Hybrid Logical Clocks)](https://cse.buffalo.edu/tech-reports/2014-04.pdf)
