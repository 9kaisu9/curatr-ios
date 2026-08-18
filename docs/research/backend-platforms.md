# Backend Platforms for Stelli

**Question:** Which backend platform can carry all four of Stelli's server-side needs *at once* — Accounts, server-authoritative Entitlements, Publishing, and converging Co-editing sync alongside offline-first local storage?

**Researched:** 2026-08-17. All prices and quotas verified against the cited pages on that date.
**Audience:** a developer new to Swift and to backend work. Jargon is explained inline the first time it appears.

---

## Summary

**The Entitlement requirement decides this.** Apple is explicit that you must not validate purchases on the device — *"Don't call the App Store server Verify Receipt endpoint from your app. You can't build a trusted connection between a user's device and the App Store directly because you don't control either end of that connection, which makes it susceptible to a machine-in-the-middle attack"* ([Validating receipts with the App Store](https://developer.apple.com/documentation/storekit/validating-receipts-with-the-app-store)). So Stelli needs somewhere that can (a) hold a private key, (b) make outbound HTTPS calls to Apple's [App Store Server API](https://developer.apple.com/documentation/appstoreserverapi), and (c) receive inbound webhooks from Apple ([App Store Server Notifications V2](https://developer.apple.com/documentation/appstoreservernotifications) requires you to *"Provide your server's HTTPS URL in App Store Connect"*).

**CloudKit has no such place.** Apple ships no compute product for CloudKit — no functions, no triggers, no server-side hooks. That is not a gap you can code around; it is the shape of the product. CloudKit is therefore disqualified as a *sole* backend, regardless of how good the rest of it is. It can only ever be "CloudKit **plus** a server", at which point you are running two systems.

**Ranked recommendation:**

| Rank | Option | One-line verdict |
|---|---|---|
| **1** | **Supabase** | The only option where Accounts, Entitlements and Publishing all fall out of *one* mechanism (Postgres Row Level Security), and where Stelli's Schema-of-typed-Fields becomes a real database schema. Its one real hole is offline-first, which is deferrable. |
| **2** | **Firebase** | Wins offline-first outright and covers everything else, but fights Stelli's relational, Schema-driven domain model, needs a second language for server code, and bills per operation with no hard spending cap. A close second — see "the question that flips 1 and 2". |
| **3** | **CloudKit + a small server** | Genuinely free, and the SwiftData integration is the cheapest possible path to offline sync for an Account's own Lists. But it structurally cannot hold Entitlements, its sync only covers the private database (so Co-editing drops you out of SwiftData entirely), and it has the worst migration story of the four. |
| **4** | **Small custom backend** | The correct baseline to measure against. Wrong for a first Swift project at 2–3h/day — it adds a whole second discipline before the app exists. |

### The question that flips ranks 1 and 2

> **Does Co-editing need to work offline on day one?**

If two people must be able to edit the same List while offline and have it converge later, Firestore's built-in offline persistence is a large, free head start and Firebase moves to #1. If Co-editing can require connectivity at first — and Stelli's own domain doc frames Co-editing as the more expensive, later-arriving capability — Supabase stays #1, because everything *else* is easier there and the offline layer can be added when it is actually needed.

---

## Vocabulary

Terms used below, in plain language:

- **RLS (Row Level Security)** — a Postgres feature where the database itself attaches a hidden `WHERE` clause to every query based on who is asking. A user physically cannot read rows the policy excludes, no matter what their client sends. Supabase's docs describe policies as *"add[ing] a `WHERE` clause to every query"* ([Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)).
- **Security Rules** — Firebase's equivalent: a small declarative language evaluated on Google's servers. *"Every database request from a Cloud Firestore mobile/web client library is evaluated against your security rules before reading or writing any data"* ([Firestore Security Rules](https://firebase.google.com/docs/firestore/security/get-started)).
- **Edge Function / Cloud Function** — a small piece of server code you deploy without running a server. This is where receipt validation lives.
- **JWS (JSON Web Signature)** — a cryptographically signed blob. Apple signs every transaction this way so a server can prove it came from Apple.
- **MAU (Monthly Active User)** — the billing unit for auth services: any account that signed in during the month.
- **Egress / outbound data transfer** — bytes leaving the cloud towards users' phones. Usually the sneakiest line on a cloud bill.
- **Offline-first** — the app writes to a local database *first* and treats the network as an optimisation, not a precondition.
- **Converging sync** — two devices that edited the same thing while apart end up agreeing, without a human resolving a conflict dialog.
- **Vendor lock-in** — how much of your work is thrown away if you leave.

---

## Comparison table

| | CloudKit | Supabase | Firebase | Custom backend |
|---|---|---|---|---|
| **1. Accounts** | Implicit — the user's iCloud identity. No account system to build, but also none you control. Requires the user to be signed into iCloud. | Supabase Auth (GoTrue). Native Sign in with Apple via `signInWithIdToken` ([docs](https://supabase.com/docs/guides/auth/social-login/auth-apple)). Accounts are rows you own. | Firebase Auth. 50K MAU free ([pricing](https://firebase.google.com/pricing)). Accounts are Google-managed records. | You build it. Weeks of work, all of it solved elsewhere. |
| **2. Server-side Entitlements** | ❌ **No server-side compute exists.** See analysis below. | ✅ Edge Functions (Deno/TypeScript) + secrets + RLS. Entitlement is a Postgres row only the service role can write. | ✅ Cloud Functions (Node/TS/Python) + Security Rules. **Requires the Blaze billing plan** ([docs](https://firebase.google.com/docs/functions)). | ✅ Trivially. |
| **3. Publishing to non-users** | ⚠️ Only via the public database + CloudKit JS/Web Services, whose reference doc was last updated **2016-06-13**. CKShare is not an answer: participants *"must have an active iCloud account"* and are capped at 100 ([CKShare](https://developer.apple.com/documentation/cloudkit/ckshare)). | ✅ The `anon` role — *"For unauthenticated, public access"* ([roles](https://supabase.com/docs/guides/database/postgres/roles)) — plus one RLS policy (`is_published = true`). Serves JSON via PostgREST or HTML via an Edge Function. | ✅ `allow read: if resource.data.published == true;` plus Firebase Hosting for a web page. | ✅ Trivially. |
| **4a. Offline-first (own Lists)** | ✅ **Best in class.** One line of SwiftData config. | ⚠️ **Nothing in the box.** Roll your own on a local SwiftData store, or add PowerSync. | ✅ *"For Android and Apple platforms, offline persistence is enabled by default"* ([docs](https://firebase.google.com/docs/firestore/manage-data/enable-offline)). | ❌ You build the entire sync engine. |
| **4b. Converging Co-edit sync** | ⚠️ Optimistic-lock conflicts you resolve by hand (`serverRecordChanged` hands you client/server/ancestor copies). And **SwiftData cannot do it at all** — see below. | ⚠️ Realtime gives you change delivery; convergence is last-write-wins per statement unless you design otherwise. | ⚠️ Same: Firestore delivers changes; last-write-wins per field unless you use transactions. | ❌ You build it. |
| **Data model fit for Schema/Fields** | Weak. CloudKit record types are loosely typed and schema changes require a manual dev→production promotion step. | ✅ **Strong.** Field Types become real Postgres columns/constraints; a Schema is a real table definition. | Weak. Firestore is schemaless documents; you enforce Field Types in app code or in the rules DSL, not in the database. | Whatever you build. |
| **Swift SDK maturity** | First-party Apple framework. | [supabase/supabase-swift](https://github.com/supabase/supabase-swift) — officially supported since April 2024, MIT, 1,277★, 24 open issues, releases roughly weekly (v2.55.1 on 2026-08-13). | [firebase/firebase-ios-sdk](https://github.com/firebase/firebase-ios-sdk) — 6,655★, 441 open issues, monthly releases (12.17.0 on 2026-07-28). Larger, older, more documented; also more open issues. | n/a — you'd use URLSession. |
| **Lock-in** | **Highest.** Also Apple-only forever. | **Lowest.** Open-source, Postgres, `pg_dump` gets everything, self-hostable. | High. Proprietary document store + proprietary rules language. | None. |

---

## CloudKit

### What it is

Apple's own cloud storage, wired directly into the OS. There are three databases per app *container*: a **public** database shared by all users, a **private** database per user (stored in that user's own iCloud), and a **shared** database for records a user has explicitly shared. Apple describes it as: *"Each container has a single public database that is shared among all users of the app. Individual app users also have exclusive access to their own private database… [and] a shared database"* ([Designing with CloudKit](https://developer.apple.com/icloud/cloudkit/designing/)).

### Can Entitlements live here, server-side?

**No.** Two independent findings:

1. **There is no compute.** CloudKit exposes storage, sync, subscriptions/push and a web API. It does not offer functions, triggers or any way to run your code on Apple's side. Nothing in Apple's CloudKit documentation describes such a facility, and Apple markets no product that provides one. *(Negative finding — see "What I could not verify".)* Since Entitlements must be derived from calls to the App Store Server API, and those calls need a private key and a webhook endpoint, there is nowhere in CloudKit to put them.

2. **Even the escape hatch is blocked for private data.** CloudKit does have a server-to-server credential, announced in [Feb 2016](https://developer.apple.com/news/?id=02042016a) — but the reference is explicit about its reach: *"Use a server-to-server key to access the public database of a container as the developer who created the key"* ([Composing Web Service Requests](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/SettingUpWebServices.html)). **A server can never write into a user's private database.** So an Entitlement record cannot be placed where that user's own device would naturally read it.

You could in principle put Entitlement records in the *public* database and use CloudKit's role system — World / Authenticated / Creator, each grantable read/write/create — to make them client-read-only, then write them from your own server via a server-to-server key. But note what that sentence contains: *your own server*. At that point CloudKit is no longer the backend; it is a database your backend pokes at over a 2016-era HTTP API.

### Can it serve a Published List to someone without the app?

Partly, and awkwardly.

- **CKShare is the wrong tool.** *"CloudKit limits the number of participants in a share to 100, and each participant must have an active iCloud account"* ([CKShare](https://developer.apple.com/documentation/cloudkit/ckshare)). An influencer publishing to an audience blows through both constraints immediately. CKShare is a Co-editing tool, not a Publishing tool.
- **The public database + CloudKit JS / Web Services** is the real path. The World role *"includes all iCloud users, whether or not they are authenticated"*, so an unauthenticated read of the public database is possible with just an API token. But **you still have to build and host the web page yourself**, so CloudKit does not save you from having a server, and [CloudKit Web Services Reference](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/index.html) sits in Apple's *documentation archive* with a footer reading **"Updated: 2016-06-13"**. [CloudKit JS](https://developer.apple.com/documentation/cloudkitjs) is not formally marked deprecated, but it is visibly unloved.

### Offline-first and Co-editing

This is CloudKit's genuine strength — with a sharp edge.

For an Account's **own** Lists, SwiftData + CloudKit is close to free: define your models, set a CloudKit container, and sync happens. That is the single biggest labour saving available to a first-time Swift developer anywhere in this document.

**But SwiftData only speaks to the private database.** The type that selects which database to sync with, [`ModelConfiguration.CloudKitDatabase`](https://developer.apple.com/documentation/swiftdata/modelconfiguration/cloudkitdatabase-swift.struct), offers exactly three options — `automatic`, `private(_:)`, and `none`. There is no `public` and no `shared`. The SwiftData framework's [entire public API surface](https://developer.apple.com/documentation/swiftdata) contains no sharing types at all.

**Consequence:** the moment Stelli adds Co-editing, you leave SwiftData. You either drop to Core Data's [`NSPersistentCloudKitContainer`](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer) (which does support other scopes via [`NSPersistentCloudKitContainerOptions.databaseScope`](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontaineroptions/databasescope) and ships share-acceptance APIs), or you hand-write CloudKit calls. For a first Swift project, "learn SwiftData, then learn Core Data too" is a real and unbudgeted cost.

Conflict resolution is manual. On a collision CloudKit raises [`serverRecordChanged`](https://developer.apple.com/documentation/cloudkit/ckerror/code/serverrecordchanged) and hands you three copies of the record — client, server, and common ancestor — for you to merge. That is a decent primitive, but it is not automatic convergence.

### Cost

⚠️ **Apple no longer publishes CloudKit pricing.** The [live CloudKit page](https://developer.apple.com/icloud/cloudkit/) today contains no pricing, quota or overage information at all — only the marketing claim *"get up to 1PB of storage for your app's public data."*

The last version of that page carrying real numbers is in the Internet Archive. Present in the [2019-06-06 snapshot](https://web.archive.org/web/20190606075157/https://developer.apple.com/icloud/cloudkit/) and still present in the [2021-01-26 snapshot](https://web.archive.org/web/20210126122250/https://developer.apple.com/icloud/cloudkit/); **gone** by the [2021-10-20 snapshot](https://web.archive.org/web/20211020090257/https://developer.apple.com/icloud/cloudkit/). Verbatim from that page:

> Base free allowance: **10 GB** asset storage, **100 MB** database storage, **2 GB** data transfer, **40** requests per second.
> Scaling per active user: **250 MB** asset storage, **2.5 MB** database storage, **50 MB** data transfer, **10 requests per 100k users**.
> Overage fees: Asset storage **$0.03/GB** · Database storage **$3.00/GB** · Data transfer **$0.10/GB** · Requests per sec **$100 per 10 requests**.

And crucially: *"Since user data and documents stored in iCloud are not counted toward your app's CloudKit usage, you'll have plenty of space to acquire more users without worrying about costs."* — i.e. **the private database is free to you at any scale**; it consumes the user's own iCloud allowance.

Against Stelli's workload (see assumptions below) these allowances are not remotely threatened at 10,000 users. **CloudKit's cash cost is realistically $0.** The catch is that this is a 2021 figure Apple has since stopped publishing, and you have no contractual page to point at.

### Lock-in and migration

**The worst of the four, structurally — not just contractually.**

- You cannot bulk-export your users' data. Server-to-server keys reach only the public database. There is no admin path to the private databases where all the Lists live.
- Migration therefore has to happen **on each device, one user at a time**: ship an app update that reads the local store and uploads it to the new backend, then wait for every user to open the app. Users who never update are stranded.
- CloudKit is Apple-only. No Android client, no web client for a user's *own* data, ever. If Stelli's Publishing/Importing story ever wants a web audience with accounts, this ceiling is hard.

### Suitability for a first-time Swift developer

Mixed, and worse than it first looks. The SwiftData path is the friendliest on-ramp in this whole comparison — *for a single-user, offline-syncing app with no server logic*. Stelli is not that app. Adding Entitlements means a second system; adding Co-editing means abandoning SwiftData for Core Data. And CloudKit's operational failure modes (schema promotion from development to production, sync silently not happening) are famously opaque, with no server-side logs you control.

---

## Supabase

### What it is

A managed Postgres database with auth, an auto-generated REST API (PostgREST), realtime change streams, file storage and Edge Functions layered on top. Everything is standard Postgres underneath.

### Can Entitlements live here, server-side?

**Yes, and cleanly.** [Edge Functions](https://supabase.com/docs/guides/functions) run TypeScript on a Deno runtime and can *"store credentials in Supabase project secrets and access them via environment variables"* — that is where Apple's private key goes. They can import npm packages via `npm:` specifiers ([dependencies](https://supabase.com/docs/guides/functions/dependencies)), so Apple's own [app-store-server-library-node](https://github.com/apple/app-store-server-library-node) is usable directly.

The shape:

1. App gets a signed transaction from StoreKit 2 and posts its JWS to an Edge Function.
2. The Edge Function verifies the signature and calls the App Store Server API.
3. It writes the resulting Entitlement to an `entitlements` table using the **service role** key — which bypasses RLS, and which *"should never be used in the browser or exposed to customers"*.
4. An RLS policy lets a user **read** their own Entitlement row but **never write** it.
5. Apple's [Server Notifications V2](https://developer.apple.com/documentation/appstoreservernotifications) webhook points at a second Edge Function, so renewals, expiries and refunds update the Entitlement without the app being involved.

Voice Entry metering is then a counter column, decremented inside a Postgres function — the device never gets to say how many it has used.

### Publishing and Co-editing

This is where Supabase earns its rank. Both are the *same mechanism*, differing only in the policy text:

- **Publishing:** an RLS policy on `lists` allowing `SELECT` to the `anon` role where `is_published = true`. The `anon` role is *"For unauthenticated, public access. This is the role which the API (PostgREST) will use when a user is not logged in."* A viewer with no Stelli Account and no app hits a URL and gets the List. Importing is a `INSERT … SELECT` that copies rows under the importer's Account.
- **Co-editing:** a `list_collaborators` join table and a policy allowing `UPDATE` where the caller's `auth.uid()` appears in it. Note the documented gotcha: `auth.uid()` returns null for unauthenticated callers and comparisons *fail silently*, so policies should read `auth.uid() IS NOT NULL AND auth.uid() = user_id`.

The whole permission model lives in one place, in the database, and is enforced there.

### Offline-first — the real weakness

**Supabase ships no offline sync.** The supabase-swift SDK is a networked client; if the network is gone, calls fail. Supabase's own ecosystem points at third parties for this — [PowerSync](https://supabase.com/partners/powersync), ElectricSQL, WatermelonDB, Brick — none of which are first-party.

Two realistic answers:

1. **Hand-roll it.** Keep the Account's own Lists in a local SwiftData store as the source of truth; queue mutations; push on reconnect. For single-writer data (your own Lists) this is genuinely tractable — the hard part of sync is multi-writer convergence, which single-writer data does not have. This is the recommended starting point.
2. **Add PowerSync later.** [powersync-ja/powersync-swift](https://github.com/powersync-ja/powersync-swift) is Apache-2.0, actively released (1.16.0 on 2026-08-04), but young — 59★, created Oct 2024. [Pricing](https://www.powersync.com/pricing): free up to 2 GB synced/month, 500 MB hosted, 50 peak connections (deactivates after a week idle); **Pro from $49/month** for 30 GB sync / 10 GB hosted / 1,000 connections, overage $1/GB. A self-hostable "Open Edition" exists.

Be honest about option 2's cost: it roughly triples the platform bill and adds a young dependency.

### Realtime

[Realtime](https://supabase.com/docs/guides/realtime) offers Broadcast (client-to-client messages), Presence (who's online), and Postgres Changes (database change streams). Per-plan [quotas](https://supabase.com/docs/guides/realtime/quotas): Free = 200 concurrent connections / 100 messages per second; Pro = 500 / 500; Pro without spend cap or Team = 10,000 / 2,500. Ample for Stelli. It delivers changes; it does not resolve conflicts — convergence is last-write-wins per statement unless you design a merge strategy.

### Swift SDK maturity

Solid, and this was a real question worth checking. [supabase/supabase-swift](https://github.com/supabase/supabase-swift): officially adopted by Supabase in April 2024 ([announcement](https://supabase.com/blog/supabase-swift)), MIT-licensed, 1,277★, **only 24 open issues**, last push the day of this research, and a release roughly every week (v2.50.0 through v2.55.1 all shipped between 2026-07-06 and 2026-08-13). Platform floor iOS 16+. It is modular — Auth, Realtime, Storage, PostgREST and Functions can be imported separately.

That is a healthy, maintained SDK. It is *younger and smaller* than Firebase's, and there is correspondingly less Stack Overflow sediment to search when stuck — a real consideration for a beginner, but not a maturity red flag.

### Cost

From [supabase.com/pricing](https://supabase.com/pricing):

| | Free | Pro ($25/mo) | Team ($599/mo) |
|---|---|---|---|
| MAU | 50,000 | 100,000, then $0.00325/MAU | 100,000, then $0.00325/MAU |
| Database disk | 500 MB (shared CPU, 500 MB RAM) | 8 GB/project, then $0.125/GB | 8 GB, then $0.125/GB |
| File storage | 1 GB | 100 GB, then $0.0213/GB | 100 GB |
| Egress | 5 GB (+5 GB cached) | 250 GB, then $0.09/GB (+250 GB cached, then $0.03/GB) | same |
| Edge Function calls | 500,000 | 2,000,000, then $2/million | same |
| Realtime | 200 connections / 2M messages | 500 connections / 5M messages, then $2.50/million | same |

**Free plan caveats that matter for a solo developer:** projects **pause after one week of inactivity**, and you are limited to 2 active projects. Fine for learning; not fine for a shipped app.

Compute is a separate add-on. Paid plans include **$10/mo of compute credit, enough for one Micro instance** (1 GB RAM, 2-core ARM, 60 direct connections). Upgrades: Small $15, Medium $60, Large $110.

### Lock-in

**The lowest of the four, by a wide margin.**

- Your data is Postgres. `pg_dump` gives you all of it, today, whenever you want.
- Your permission logic is standard Postgres RLS — it runs on any Postgres, not just Supabase's.
- The platform is open source and [self-hostable](https://supabase.com/docs/guides/self-hosting) via Docker (*"The fastest and recommended way to self-host Supabase is to use Docker"*), with community Helm charts for Kubernetes. Note that self-hosting drops *"branching, advanced metrics beyond logs, managed backups and PITR, analytics and vector buckets, ETL, and the platform management API."*
- What *is* Supabase-specific: the Swift client SDK's call sites, Edge Functions (Deno), and Auth (GoTrue, which is open source and does self-host). All replaceable in days, not months.

### Suitability for a first-time Swift developer

Good, with one honest warning. You will learn SQL — a second language, but the most transferable one on this list, and one whose mental model (typed columns, constraints, relations) is *exactly* Stelli's domain model. Defining a Schema of typed Fields and then querying Entries is what relational databases were built for.

The warning is offline. This is the one place Supabase will make you write code that Firebase would have given you. Budget for it, and start with the single-writer case.

---

## Firebase

### What it is

Google's mobile backend: Firestore (a document database), Authentication, Cloud Functions, Hosting, Storage. Firestore stores *documents* (JSON-ish blobs) in *collections* — there is no fixed schema and no joins.

### Can Entitlements live here, server-side?

**Yes.** [Cloud Functions](https://firebase.google.com/docs/functions) run *"JavaScript, TypeScript or Python"* on Google infrastructure, can be invoked from the client, by HTTP, or on a schedule, and can hold secrets. Apple's [app-store-server-library-node](https://github.com/apple/app-store-server-library-node) and [-python](https://github.com/apple/app-store-server-library-python) both drop straight in. The App Store Server Notifications V2 webhook points at an HTTP function.

An `entitlements/{uid}` document with a Security Rule of `allow read: if request.auth.uid == uid; allow write: if false;` is unwritable by any client while remaining freely writable by the Admin SDK (which *"bypass[es] all Cloud Firestore Security Rules"*). This is a clean, well-trodden pattern.

**One requirement to note:** Cloud Functions are **not available on the free Spark plan**. The docs say *"Upgrade your project to the pay-as-you-go Blaze pricing plan"*. So Stelli must have billing enabled from day one — even at 100 users, even while paying $0.

### Publishing and Co-editing

Both straightforward. A rule like `allow read: if resource.data.published == true;` serves a Published List to a caller with no `request.auth` at all. Firebase Hosting gives you a place to put the viewer web page, included in the same project. Co-editing is a `collaborators` map on the List document checked in the rule.

Security Rules are their own small DSL — real, but small, and unusually well documented.

### Offline-first — the standout strength

*"For Android and Apple platforms, offline persistence is enabled by default"* ([Enable offline data](https://firebase.google.com/docs/firestore/manage-data/enable-offline)). Default cache threshold 100 MB, configurable down to 1 MB or to unlimited. Listeners keep firing offline; `fromCache` on each snapshot tells you whether you are looking at possibly-stale data. Offline queries on a collection return an empty result if nothing is cached; offline document gets return an error.

This is mature, documented, and free. It is the single best reason to pick Firebase.

**Billing caveat, from the pricing page itself:** *"If offline persistence is enabled and the listener is disconnected for more than 30 minutes… you will be charged for documents and index entries read as if you had issued a brand-new query."* Offline is free; *reconnecting* is not.

### Fit for relational, Schema-driven data — the standout weakness

Stelli's core concept is a user-defined **Schema** of typed **Fields**, with **Entries** conforming to it. Firestore cannot express or enforce that. Options are all bad:

- Store Entries as free-form documents and validate Field Types **in Swift** — which means the type system Stelli sells to its users is enforced only on the device. That is the *same class of mistake* as enforcing quotas on the device.
- Validate in Security Rules — possible, but you'd be writing a type checker in a rules DSL, per Field Type, and regenerating it whenever a user edits their Schema. This does not scale to user-defined schemas.
- Validate in a Cloud Function on every write — correct, but now every Entry write costs a function invocation and a round trip, and offline writes bypass it until they sync.

Relevant hard limits ([quotas](https://firebase.google.com/docs/firestore/quotas)): max document size **1 MiB**, max 40,000 index entries per document, max subcollection depth 100. Also, Firestore has no joins — cross-List queries mean denormalising and keeping copies in sync yourself.

### Swift SDK maturity

[firebase/firebase-ios-sdk](https://github.com/firebase/firebase-ios-sdk): 6,655★, created 2017, releases roughly monthly (12.17.0 on 2026-07-28). Bigger, older and far more written-about than Supabase's — which genuinely helps a beginner searching for answers. It also carries **441 open issues**, and pulls in a large binary dependency footprint.

### Cost

Free tier ([Firebase pricing](https://firebase.google.com/pricing), confirmed on [Firestore pricing](https://cloud.google.com/firestore/pricing)):

> Stored data **1 GiB** · Document reads **50,000/day** · Document writes **20,000/day** · Document deletes **20,000/day** · Outbound data transfer **10 GiB/month**

Beyond that (us-central1, on-demand):

> Document Reads **$0.03 per 100,000** · Document Writes **$0.09 per 100,000** · Document Deletes **$0.01 per 100,000** · Stored Data **$0.000205479 per GiB** (hourly rate; ≈$0.15/GiB-month) · Internet egress **first 10 GiB free, then $0.12/GiB** to 1,024 GiB

Auth: 50,000 MAU free, then per [Identity Platform pricing](https://cloud.google.com/identity-platform/pricing) — **$0.0055/MAU** for 50k–100k, $0.0046 for 100k–1M, $0.0032 for 1M–10M, $0.0025 above. Cloud Functions: 2M invocations and 400K GB-seconds free per month, then $0.40/million.

**⚠️ The real cost risk is not the rates, it is the absence of a brake.** Straight from Google's own pricing page:

> *"Requests to Firestore and other Google Cloud services will succeed even if you have exceeded your monthly Google Cloud budget. It is your responsibility to change your usage patterns so that you [stay] within your budget."*

Budgets alert; they do not stop. Combined with per-operation billing and listener-based sync, one badly-shaped query shipped in an app update can produce a bill with no ceiling. This is a genuine operational hazard for a solo developer working 2–3h/day who is not watching dashboards.

### Lock-in

High. Firestore's document model, its Security Rules language, and its client SDK idioms are all proprietary. You *can* export (managed export to Cloud Storage), but what comes out is documents, not a relational schema — and the export does not include your rules, your indexes, or your functions. Realistically a migration means: reshape the data model, rewrite all authorisation logic, rewrite all data-access code in the app, and port the functions. Weeks, not days. Better than CloudKit (you can at least get the data out centrally, without waiting for users to update); much worse than Supabase.

### Suitability for a first-time Swift developer

Very good on paper — the best documentation and the largest community of the four, and offline works without you understanding how. The friction is elsewhere: you will write server code in a second language, you will hit the schemaless/typed-Fields mismatch early and permanently, and you will carry an uncapped bill.

---

## Small custom backend

### The baseline

Say: Swift on Vapor (one language across app and server — a real argument) or Node/TypeScript, plus managed Postgres, on Fly.io or similar.

- **Entitlements:** perfect. Apple even ships [app-store-server-library-swift](https://github.com/apple/app-store-server-library-swift), so a Vapor server could use the same language as the app.
- **Publishing:** trivial — it's a web server.
- **Accounts:** you implement Sign in with Apple token verification, session management, refresh, revocation. All solved elsewhere.
- **Offline-first + converging sync:** **you build the entire sync engine.** Change tracking, tombstones, vector clocks or version vectors, conflict merge, retry, backoff. This is a genuinely hard distributed-systems problem — it is what PowerSync and ElectricSQL exist to sell.

### Cost

[Fly.io pricing](https://fly.io/docs/about/pricing/): `shared-cpu-1x` with 256 MB is **$2.02/month**, 512 MB **$3.32/month**, 1 GB **$5.92/month**; volumes **$0.15/GB-month** (snapshots $0.08/GB-month, first 10 GB free); egress **$0.02/GB** in North America and Europe. Add managed Postgres. Realistically **$10–30/month** small, **$50–150/month** at 10,000 users.

The cash is not the cost. The cost is that you are now also on call: backups, restores tested, TLS renewal, dependency patching, monitoring, incident response — while learning Swift.

### Verdict

**Correct as a yardstick; wrong as a choice.** Every one of the four needs is achievable, and none of the platform trade-offs above bind you. But at 2–3h/day, with Swift itself as the primary unknown, the sync engine alone can consume the entire budget for a year and produce no user-visible feature.

---

## Cost at 100 / 1,000 / 10,000 users

### Assumptions (stated so you can disagree with them)

| Assumption | Value |
|---|---|
| Structured data per Account | ~0.5 MB (≈8 Lists, ≈400 Entries at ~1 KB each) |
| Media (photos for Media Fields) | **Excluded.** Goes to object storage in every option; costed separately. |
| Writes per Account per month | 200 |
| Reads per Account per month | 2,000 |
| Entitlement checks per Account per month | 30 (one per app launch) |
| Publishing | 5% of Accounts publish 1 List; 100 views/month each; ~50 Entries read per view |
| Egress per Account per month | 20 MB |
| MAU | = total users (worst case) |

### Result

| Users | CloudKit | Supabase | Firebase | Custom |
|---|---|---|---|---|
| **100** | **$0** + ~$0–5/mo for the mandatory side-server | **$0** on Free (but pauses after 1 week idle, 500 MB cap) → **$25/mo** Pro realistically | **~$0** — all within free quota, but Blaze billing must be enabled | **$10–20/mo** |
| **1,000** | **$0** + ~$3–10/mo side-server | **$25/mo** (Pro; everything inside quota) | **~$1.50/mo** (reads $0.23, egress $1.20; writes/storage/auth/functions free) | **$15–40/mo** |
| **10,000** | **$0** + ~$10–30/mo side-server. Public-DB allowance at 10k users ≈ 25 GB DB storage, 500 GB transfer, 2.5 TB assets — untouched. | **$25–85/mo** (Pro $25; 5 GB data < 8 GB, 200 GB egress < 250 GB, 300k function calls < 2M, 10k MAU < 100k; add Small $15 or Medium $60 compute if Micro is undersized). **+$49/mo if PowerSync is adopted.** | **~$31/mo** (reads $6.30, writes $1.26, storage ~$0.60, egress $22.80; auth and functions free) | **$50–150/mo** |

### Reading the table

Three things matter more than the totals:

1. **The numbers are all small.** At 10,000 users every option is under ~$150/month. **Do not choose on price.** Choose on which platform can actually carry all four needs and which one you can still be productive in eighteen months from now.
2. **Firebase's shape is different from the others.** Supabase and a custom backend are *flat* — you pay for a box and use it. Firebase is *per-operation* with no hard cap. At these scales that is cheap; it is also the only option where a code change can multiply your bill without you doing anything.
3. **CloudKit's $0 is real but incomplete.** It excludes the server you are forced to run anyway for Entitlements, and it rests on a pricing table Apple stopped publishing five years ago.

---

## What I could not verify

Stated plainly, because guessing here would be worse than admitting it.

1. **Current CloudKit pricing and quotas.** Apple does not publish them. The [live page](https://developer.apple.com/icloud/cloudkit/) has no pricing section; I confirmed the numbers exist in the [2021-01-26 Internet Archive snapshot](https://web.archive.org/web/20210126122250/https://developer.apple.com/icloud/cloudkit/) and are absent from the [2021-10-20 one](https://web.archive.org/web/20211020090257/https://developer.apple.com/icloud/cloudkit/). **All CloudKit cost figures here are ≥5 years old and unconfirmed.** Apple directs you to the CloudKit Console for your own quota and usage, which requires a signed-in developer account. **Recommend: check the Console before committing.**

2. **That CloudKit has no server-side compute — this is a negative finding.** I found no Apple documentation offering functions, triggers or hooks, and no Apple product that provides them. Absence of documentation is strong but not the same as an explicit statement. I could not find Apple saying "there is no server-side execution in CloudKit" in so many words.

3. **Whether a CloudKit server-to-server key can bypass record-type role permissions.** The plan of "make Entitlement records client-read-only via the Creator role, write them from a server-to-server key" depends on the container owner's key not being subject to those roles. The archived Web Services reference says the key acts *"as the developer who created the key"* but does not say how that interacts with security roles. **Unverified — would need a test container.**

4. **Whether an unauthenticated non-Apple client can read the CloudKit public database.** The World role *"includes all iCloud users, whether or not they are authenticated"* — the phrase says *iCloud users*, which is ambiguous about someone with no Apple account at all. Load-bearing for Publishing on CloudKit. **Unverified.**

5. **The exact Firestore storage rate unit.** The pricing page shows `$0.000205479` against "Stored Data / GiB" behind an hourly/monthly toggle I could not operate from a scraper. ×730 hours ≈ $0.15/GiB-month, which is in the right range but does not match the $0.18/GiB-month figure commonly quoted for multi-region. Immaterial at Stelli's scale (single-digit dollars), but the figure above is approximate.

6. **Supabase's precise MAU definition for billing.** The billing docs list MAU as a billable item and quote quotas, but I could not find the definition of what counts as "active". The Firebase/Identity Platform side *is* defined: *"Any account that has signed in within a given month is considered an active user."* Both platforms' 50k–100k free MAU allowances are far above Stelli's modelled scale, so this does not change the ranking.

7. **What happens on Supabase's Free plan when you exceed a quota** (throttle? block? forced upgrade?) — not stated on the pages I read. Also unverified: whether Pro has a spend cap by default. Supabase's Realtime quota table distinguishes "Pro" from "Pro (no spend cap)", implying a cap exists, but I could not find it documented.

8. **Whether WWDC 2026 changed SwiftData's CloudKit sharing story.** The [SwiftData framework page](https://developer.apple.com/documentation/swiftdata) shows no sharing APIs and [`CloudKitDatabase`](https://developer.apple.com/documentation/swiftdata/modelconfiguration/cloudkitdatabase-swift.struct) still offers only `automatic`/`private`/`none` as of today. A WWDC26 SwiftData session exists that I did not watch, and a `CKShareRequestAccessOperation` appears in recent CloudKit release notes. **The API surface says no; I did not watch the session to confirm.**

9. **Real-world reliability of the Supabase Swift SDK.** Repository health is strong (24 open issues, weekly releases, official support since 2024). Whether it is *pleasant* under real offline/flaky-network conditions is a question the metrics cannot answer.

10. **Firestore's per-document write throughput limit.** The quotas page documents document size, index entries and subcollection depth, but I could not find the sustained writes-per-second-per-document figure there. Relevant only if a Co-edited List is modelled as a single hot document — which it should not be.

---

## Recommendation, restated

**Build on Supabase.** It is the only option where Accounts, Entitlements and Publishing all fall out of one mechanism you can reason about in one place, and the only one where Stelli's central idea — a user-defined Schema of typed Fields — becomes a real database schema rather than a convention you enforce in Swift.

Sequence the work so the weakness lands last:

1. **Accounts** — Sign in with Apple → `signInWithIdToken`. Small, and it unblocks everything.
2. **Lists/Schema/Fields/Entries in Postgres**, with a local SwiftData store as a read cache. Online-only at first. This is where you learn Swift, and it is the right place to be slow.
3. **Entitlements** — one Edge Function for StoreKit validation, one for the App Store Server Notifications V2 webhook, one `entitlements` table that clients can read and never write.
4. **Publishing** — one RLS policy plus one Edge Function that renders a List as a page. This is nearly free once step 2 exists.
5. **Offline-first for own Lists** — a mutation queue over the local SwiftData store. Single-writer, therefore tractable.
6. **Co-editing** — last, and only then decide between hand-rolled merge and adopting PowerSync.

**Revisit if:** offline Co-editing turns out to be a day-one requirement (→ Firebase), or Stelli commits permanently to Apple-only *and* someone finds a way to enforce Entitlements without a server (→ CloudKit; but per this research, that way does not exist).

---

## Sources

**Apple — StoreKit and App Store Server**
- [Validating receipts with the App Store](https://developer.apple.com/documentation/storekit/validating-receipts-with-the-app-store)
- [App Store Server API](https://developer.apple.com/documentation/appstoreserverapi)
- [App Store Server Notifications](https://developer.apple.com/documentation/appstoreservernotifications)
- [Transaction.currentEntitlements](https://developer.apple.com/documentation/storekit/transaction/currententitlements)
- [Simplifying your implementation by using the App Store Server Library](https://developer.apple.com/documentation/appstoreserverapi/simplifying-your-implementation-by-using-the-app-store-server-library)
- [apple/app-store-server-library-swift](https://github.com/apple/app-store-server-library-swift) · [-node](https://github.com/apple/app-store-server-library-node) · [-python](https://github.com/apple/app-store-server-library-python) · [-java](https://github.com/apple/app-store-server-library-java)

**Apple — CloudKit / SwiftData / Core Data**
- [CloudKit (live product page)](https://developer.apple.com/icloud/cloudkit/)
- [CloudKit page, 2019-06-06 archive (pricing table)](https://web.archive.org/web/20190606075157/https://developer.apple.com/icloud/cloudkit/)
- [CloudKit page, 2021-01-26 archive (pricing still present)](https://web.archive.org/web/20210126122250/https://developer.apple.com/icloud/cloudkit/)
- [CloudKit page, 2021-10-20 archive (pricing removed)](https://web.archive.org/web/20211020090257/https://developer.apple.com/icloud/cloudkit/)
- [Designing with CloudKit](https://developer.apple.com/icloud/cloudkit/designing/)
- [CloudKit Web Services Reference (archive, updated 2016-06-13)](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/index.html)
- [Composing Web Service Requests (server-to-server key scope)](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/SettingUpWebServices.html)
- [CloudKit Now Supports Server-to-Server Web Service Requests (2016)](https://developer.apple.com/news/?id=02042016a)
- [CloudKit JS](https://developer.apple.com/documentation/cloudkitjs)
- [CKShare](https://developer.apple.com/documentation/cloudkit/ckshare)
- [CKError.Code.serverRecordChanged](https://developer.apple.com/documentation/cloudkit/ckerror/code/serverrecordchanged)
- [SwiftData](https://developer.apple.com/documentation/swiftdata)
- [ModelConfiguration.CloudKitDatabase](https://developer.apple.com/documentation/swiftdata/modelconfiguration/cloudkitdatabase-swift.struct)
- [NSPersistentCloudKitContainer](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer)
- [NSPersistentCloudKitContainerOptions.databaseScope](https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontaineroptions/databasescope)

**Supabase**
- [Pricing](https://supabase.com/pricing)
- [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Postgres roles (`anon` / `authenticated`)](https://supabase.com/docs/guides/database/postgres/roles)
- [Edge Functions](https://supabase.com/docs/guides/functions) · [Dependencies (npm support)](https://supabase.com/docs/guides/functions/dependencies)
- [Realtime](https://supabase.com/docs/guides/realtime) · [Realtime quotas](https://supabase.com/docs/guides/realtime/quotas)
- [Sign in with Apple](https://supabase.com/docs/guides/auth/social-login/auth-apple)
- [Self-hosting](https://supabase.com/docs/guides/self-hosting)
- [supabase/supabase-swift](https://github.com/supabase/supabase-swift) · [Supabase Swift announcement](https://supabase.com/blog/supabase-swift)
- [PowerSync partner page](https://supabase.com/partners/powersync) · [PowerSync pricing](https://www.powersync.com/pricing) · [powersync-ja/powersync-swift](https://github.com/powersync-ja/powersync-swift)

**Firebase / Google Cloud**
- [Firebase pricing](https://firebase.google.com/pricing)
- [Firestore pricing (rates, egress, budget warning)](https://cloud.google.com/firestore/pricing)
- [Identity Platform pricing (per-MAU bands)](https://cloud.google.com/identity-platform/pricing)
- [Enable offline data](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- [Get started with Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [Cloud Functions for Firebase](https://firebase.google.com/docs/functions)
- [Firestore quotas and limits](https://firebase.google.com/docs/firestore/quotas)
- [firebase/firebase-ios-sdk](https://github.com/firebase/firebase-ios-sdk)

**Custom backend**
- [Fly.io pricing](https://fly.io/docs/about/pricing/)
