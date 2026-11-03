# Usage Data: which way to collect it

**Ticket:** [#247](https://github.com/9kaisu9/stelli-ios/issues/247), against its Agent Brief
**Date:** 2026-11-03. Every page and price below was checked on this date.
**Status:** Research complete. The recommendation is a proposal for Kai to choose from, not an ADR.

"Usage Data" is used as the brief defines it: what the app reports about what happened in it, never
what it was about. The word "tracking" appears here only in Apple's narrower sense. Anything I
couldn't confirm is marked **[unconfirmed]** and gathered under
[What I could not verify](#what-i-could-not-verify). Legal questions are flagged for the lawyer, not
answered.

---

## Summary

**Verdict: PostHog's EU Cloud on its free plan, called directly through its capture API with no SDK
in the app. Curatr's own events table is the fallback.**

No option fails a hard limit outright. Two pass the limits but can't follow the brief's other rules
as they stand:

| Option | Hard limits | The problem that decides it |
|---|---|---|
| **PostHog EU** | Pass, with settings | Answers every question at $0. It's a new processor with a US parent, and its SDK keeps one ID across a reset, which is why the app should skip the SDK |
| **Own table** | Pass | Follows every rule most exactly and adds no processor. But Curatr builds and protects a public endpoint, Kai reads results through SQL, and events sit in the same database as Accounts |
| **TelemetryDeck** | Pass | **Doesn't meet the 12-month rule as published.** Its docs say it has no schedule to delete cold-storage events and expects to after 7 to 10 years. Its agreement also says it isn't a processor at all |
| **Aptabase** | Pass | **Doesn't meet the 12-month rule** (data kept up to 5 years, no setting documented) and has no install-level linking or funnels, by design |

Three findings Kai should see before choosing:

1. **"Not linked to an Account" isn't the same as Apple's "not linked to you".** Apple says personal
   data under privacy law [counts as linked](https://developer.apple.com/app-store/app-privacy-details/).
   So the nutrition label depends on the lawyer's answer about the install ID, under any option.
2. **A vendor's SDK can quietly break the ID rule.** PostHog's iOS SDK keeps a `$device_id` that
   `reset()` doesn't delete. This is why the recommendation avoids the SDK.
3. **The own table's cleanest-looking route breaks the linking rule.** Curatr's Supabase client
   attaches the signed-in session to Function calls, so sending events through it would send the ID
   alongside the Account. It needs a separate, unauthenticated route.

The research didn't show that any of the brief's decisions can't work. Four of them have costs Kai
should know about, listed under [Where the brief's rules bite](#where-the-briefs-rules-bite).

---

## Hard limits

| | TelemetryDeck | Aptabase | PostHog EU | Own table |
|---|---|---|---|---|
| **Stored in the EU** | Pass. [Hetzner, Helsinki](https://telemetrydeck.com/blog/europe-based-app-analytics-service/) | Pass. [Germany](https://aptabase.com/legal/privacy), [EU-only per its DPA](https://aptabase.com/legal/dpa) | Pass for storage. [AWS Germany](https://posthog.com/subprocessors). Not everything stays in the EU, see below | Pass. Database in `eu-west-1`, if the Function is pinned there |
| **About $10 a month or less at launch** | Pass. Free to 50K, then €7.50 to €9 | Pass, at the ceiling. Free to 20K, then $10 | Pass. Free to 1M | Pass, assuming Curatr already pays for Supabase Pro **[unconfirmed]** |
| **Session replay off** | Pass. No replay product in the SDK I read | Pass. No replay product | Pass. [Off by default](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogConfig.swift), and impossible with no SDK | Pass. Doesn't exist |
| **No content in events** | Pass. SDK sends only what's called, plus device metadata | Pass. SDK sends only what's called | **Pass only with settings** if using the SDK. Pass by construction with no SDK | Pass by construction, and the server can refuse anything else |
| **Result** | Not rejected | Not rejected | Not rejected | Not rejected |

"Stored in the EU" is narrower than "stays in the EU". Each option's own section says what leaves.

## Prices at launch volume

Curatr has no real numbers yet, so these are my assumptions, not forecasts. They count people who
said yes and were active that month, and about ten kinds of event.

| Scenario | Active installs that said yes | Events each per month | Events per month |
|---|---|---|---|
| Low | 200 | 40 | 8,000 |
| **Launch (the one to judge by)** | 1,000 | 50 | 50,000 |
| High | 5,000 | 100 | 500,000 |

| | Low | Launch | High | What happens over the limit |
|---|---|---|---|---|
| **TelemetryDeck** ([plans](https://dashboard.telemetrydeck.com/plans)) | €0 | €0, right at the 50K limit | €7.50 a month billed annually for the 750K plan, or [€9 monthly](https://telemetrydeck.com/comparison/mixpanel-alternative/) | Free: ingestion stops until the next month. Paid: moved up a plan after two months over |
| **Aptabase** ([pricing](https://aptabase.com/pricing)) | $0 | **$10** (200K plan) | **$20** (1M plan), over the ceiling | Analytics pause until next month, with no extra charge |
| **PostHog** ([pricing](https://posthog.com/pricing), [per event](https://posthog.com/docs/product-analytics/pricing)) | $0 | $0 | $0 | With no card on file, usage stops at the limit, so it can't charge. 1M to 2M events then cost $0.00005 each |
| **Own table** ([Supabase pricing](https://supabase.com/pricing)) | $0 extra | $0 extra | $0 extra | Pro includes 2M Function invocations and 8 GB of disk. By my estimate of about 200 bytes a row with indexes, 12 months of the High scenario is about 1.2 GB |

TelemetryDeck's own automatic signals count toward its limit unless they're turned off, which matters
at exactly 50K. I didn't check the euro to dollar rate, but €9 is close to the ceiling. The own table's
figure assumes Curatr is on Supabase Pro. The Free plan has a 500 MB limit and pauses after a week
of inactivity, so it can't carry a shipped app regardless.

---

## TelemetryDeck

### Automatic capture and IDs

I read the [Swift SDK](https://github.com/TelemetryDeck/SwiftSDK) on `main` (3.0 beta) and checked
the defaults quoted here against the latest stable release, 2.14.2.

- **It isn't quite "nothing automatic".** Its [privacy FAQ](https://telemetrydeck.com/docs/guides/privacy-faq/)
  says it collects nothing automatically, but the SDK sends `TelemetryDeck.Session.started` by default
  ([`sendNewSessionBeganSignal`](https://github.com/TelemetryDeck/SwiftSDK/blob/main/Sources/TelemetryDeck/TelemetryClient.swift))
  and `Acquisition.newInstallDetected` on first run. The first can be turned off. No screen text is
  captured in what I read.
- **Every signal carries extra properties Curatr doesn't choose:** device model, screen size, time
  zone, locale, region, colour scheme, accessibility settings, hour of day and session statistics
  ([`Signal.swift`](https://github.com/TelemetryDeck/SwiftSDK/blob/main/Sources/TelemetryDeck/Signals/Signal.swift)).
  None is content, but this sits badly with the brief's fixed, preset properties. I found no setting
  that removes them. Using its [ingest API](https://telemetrydeck.com/docs/ingest/default-parameters/)
  directly instead of the SDK might avoid this **[unconfirmed]**.
- **The default ID is `identifierForVendor`**, salted and hashed. It [can be replaced](https://github.com/TelemetryDeck/SwiftSDK/blob/main/Sources/TelemetryDeck/TelemetryDeck.swift)
  with `updateDefaultUserID(to:)`, so Curatr could hold its own random ID and create a new one, or
  remove it, under the brief's rules. The server [hashes it again](https://telemetrydeck.com/docs/articles/anonymization-how-it-works/).
- **One thing survives a new ID.** The SDK keeps `firstSessionDate` and session counts in its own
  `UserDefaults` and sends them with signals, so an install could look continuous across sign-out. I
  read this and didn't test it, or test whether `sessionStatsEnabled = false` fully stops it.
- **IP:** the FAQ says IP addresses are never stored. Its parameter list has
  [a country code taken from the origin IP](https://telemetrydeck.com/docs/ingest/default-parameters/),
  so the IP is used on arrival.
- **Debug builds** send signals marked as test mode, so Curatr must not start the SDK in Debug or on
  the Simulator.

### Where the data is

[Hetzner in Helsinki since April 2026](https://telemetrydeck.com/blog/europe-based-app-analytics-service/),
with Azure for static files and AWS for "certain components for individual customers". Another page
[still says Nuremberg, Amsterdam and Frankfurt](https://telemetrydeck.com/use-case/architecture-security/),
all EU. On 2026-11-03, `nom.telemetrydeck.com` resolved to a Hetzner address in Helsinki, which fits
the first. It publishes no subprocessor list, and [its DPA names no providers](https://telemetrydeck.com/dpa/).

### Retention: the main problem

Its own pages disagree, and the most specific one fails the brief:

- [Plans page](https://dashboard.telemetrydeck.com/plans): 3 months on Free, 24 months on self-service plans, and elsewhere on the same page "the default 90 days".
- [Privacy FAQ](https://telemetrydeck.com/docs/guides/privacy-faq/), updated Aug 2026: "no schedule to delete cold-storage events", expected after 7 to 10 years but not guaranteed. When an account closes, analytics data is kept.
- [Architecture page](https://telemetrydeck.com/use-case/architecture-security/): "one-time or an automatic deletion" is available if you contact them.

So 12-month deletion is **possible only by asking, and I can't confirm it covers cold storage or is
offered at this price**. It would need a written answer before this option could be chosen.

### Whether it's a processor

Its [agreement](https://telemetrydeck.com/dpa/) says it doesn't process personal data, processes
"neither on behalf of nor at the instruction of the Client", and is neither a processor nor a joint
controller. Curatr would have no Art. 28 contract and "no influence over the purposes and means".
Its FAQ also says no consent or privacy policy mention is needed, which the brief says not to rely
on. If the lawyer considers the install ID personal data, this clause becomes a real problem. The
binding version of that agreement is the German one.

### What it answers

Funnels exist, but [its query reference](https://telemetrydeck.com/docs/tql/funnel/) describes each
step as the intersection of users who sent both signals, with no order or time window, and timestamps
are rounded to the hour. See the [comparison](#what-each-option-can-answer).

### Setup, upkeep and paperwork

Small setup and little upkeep: add a package, gate it behind consent, and build dashboards in its
query editor. It adds a vendor who says it isn't a processor. See the [paperwork table](#what-each-option-adds-to-the-paperwork).

---

## Aptabase

### Automatic capture and IDs

I read the [Swift SDK 0.4.0](https://github.com/aptabase/aptabase-swift).

- **Nothing automatic.** Events go only when the app calls `trackEvent`. Error reports go only when
  the app calls `trackError`.
- **No ID can be set.** The SDK generates a [session ID kept in memory](https://github.com/aptabase/aptabase-swift/blob/0.4.0/Sources/Aptabase/AptabaseClient.swift)
  that lasts until one hour of inactivity or the next launch. There's no install ID and no way to set one.
- **The server makes a daily ID** by [hashing IP and User-Agent with a salt that rotates every 24 hours](https://aptabase.com/legal/privacy).
  Curatr can't reset it, so someone who signs out keeps the same one that day, which doesn't fit "a new
  ID on sign-out".
- **An install ID could be sent as a custom property**, but then it's outside what its
  [DPA lists as the data](https://aptabase.com/legal/dpa), its [App Privacy advice](https://aptabase.com/docs/apple-app-privacy)
  ("skip the Identifiers section") stops applying, and the dashboard still wouldn't use it.
- **Debug builds** send events into a separate [Debug mode](https://aptabase.com/docs/build-modes) unless Curatr doesn't start it.

### Where the data is

Germany for EU accounts. The [DPA](https://aptabase.com/legal/dpa), dated July 2026, names Tinybird
(Spain) and AWS, both EU-only for the EU region, with a Romanian company, Technov Solutions SRL, as
processor under Romanian law. It's a real Art. 28 contract, which is a point in its favour.

**One gap:** on 2026-11-03, `eu.aptabase.com` resolved to `eu-aptabase.b-cdn.net` and answered with
`server: BunnyCDN-DE1`. Bunny isn't in the DPA's list of sub-processors. Whether it counts, and where
it serves users outside Germany, is **[unconfirmed]**.

### Retention: fails the rule

[Up to 5 years](https://aptabase.com/legal/dpa). I found no setting to shorten it. The only deletion
documented is deleting the whole app or account. Doing that every year would throw away everything.
It would need a written answer from them.

Self-hosting would give control, but it means running a server, and its
[self-hosting repo](https://github.com/aptabase/self-hosting) was last pushed in July 2024. I didn't
assess it further: running a server would remove most of the reason to choose it.

### What it answers

Its own [about page](https://aptabase.com/about) says it can't report per-user retention or "funnels
tied to individual people". There's [no public query API](https://aptabase.com/docs), only CSV export
and an MCP server over the dashboard. Counting events can stand in for a funnel, but only roughly.

### Setup, upkeep and paperwork

The smallest of the four to set up, and the only one that costs money in the Launch scenario. It's a
small project: 48 stars on the Swift SDK and about 1,900 on the main repo, though both were active in
the last two weeks. Paperwork is in the [table below](#what-each-option-adds-to-the-paperwork).

---

## PostHog EU

### Why the SDK is the wrong way in

I read the [iOS SDK 3.93.3](https://github.com/PostHog/posthog-ios). Left at its defaults it's the
furthest of the four from this brief.

| Setting ([`PostHogConfig.swift`](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogConfig.swift)) | Default | Needs to be |
|---|---|---|
| `host` | **`https://us.i.posthog.com`, the US** | `https://eu.i.posthog.com` |
| `captureApplicationLifecycleEvents` | on | off |
| `captureScreenViews` (swizzles `viewDidAppear`) | on | off |
| `captureElementInteractions`, SwiftUI equivalent | off | off |
| `captureAutocaptureElementText` | **on** | off |
| [`rageClickConfig.enabled`](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/Autocapture/PostHogRageClickConfig.swift) | **on, independent of the above** | off |
| `enableSwizzling` | on | off |
| `sessionReplay` | off | off, and off in project settings |
| `surveys`, `preloadFeatureFlags`, `sendFeatureFlagEvent` | on | off |
| `capturePushNotificationSubscriptions`, `capturePushNotificationOpened` | on | off |
| `errorTrackingConfig.autoCapture` | off | off |
| `personProfiles` | `.identifiedOnly` | `.never` |
| `disableGeoIp` | off | on |
| `optOut` | off | on, or don't call `setup` until yes |

For screen names, the SDK uses the view controller's class name and only falls back to its `title` for
a plain `UIViewController` ([source](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/UIViewController.swift)).
So content wouldn't normally appear, but "normally" isn't the brief's standard. A
[`beforeSend` hook](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogConfig.swift)
could drop anything off the fixed list, as a second safeguard.

**The ID rule is where the SDK fails.** `reset()` deletes the anonymous ID but
[not `posthog.deviceId`](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogStorage.swift).
That ID is [created at setup and described as stable for the install](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogStorageManager.swift),
and it's [sent on feature-flag requests](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogApi.swift).
`reset()` itself [reloads flags](https://github.com/PostHog/posthog-ios/blob/3.93.3/PostHog/PostHogSDK.swift).
So one ID could outlive sign-out, Account Deletion and withdrawn consent, with no public way to remove
it. `reset()` also deletes the saved opt-out, and doesn't clear queued events, so the order of calls
matters. I read this code and didn't run it.

### The route that fits: the capture API

PostHog's [capture API](https://posthog.com/docs/api/capture) accepts a plain HTTPS `POST` to
`https://eu.i.posthog.com/batch/`, with a project token, a `distinct_id` and properties. Setting
`$process_person_profile: false` makes an anonymous event, and the docs say to use a random UUID as
the ID. The app would then:

- Keep `supabase-swift` as its only package.
- Have nothing automatic that could capture anything: no swizzling, no screen names, no replay code.
- Send only events from the fixed list, with an ID it created, can replace and can delete.

The cost is a small Swift client with a queue, batching and retries. Curatr already has a similar
outbox for transcripts (`transcriptOutbox` in `AuthSessionStore`).

### Where the data is, and what isn't in the EU

- **Stored:** [AWS Germany](https://posthog.com/subprocessors), with Modal Labs in Germany for compute and Wiz in Germany and France for security scanning.
- **In transit:** Cloudflare is listed for "global edge locations". On 2026-11-03, `eu.i.posthog.com` resolved directly to an AWS load balancer in `eu-central-1`, so ingestion may not pass through it **[unconfirmed]**.
- **Access:** its [AI FAQ](https://posthog.com/docs/posthog-ai/faq) says that for EU Cloud it has subprocessors outside the EU and staff may access data from outside the EU, including for support, under an adequacy decision, the Data Privacy Framework or SCCs.
- **Contract:** the counterparty is [PostHog, Inc.](https://posthog.com/dpa), a US company. The DPA is a real processor agreement, available on any plan, and says it won't sell the data or use it for anything but providing the service.
- **AI features:** their subprocessors apply only if enabled. Turn them off [in organization settings](https://posthog.com/docs/posthog-ai/faq). I could only read the core tab of the subprocessor table **[unconfirmed]** for the AI and internal tabs.

If Kai reads "stored in the EU" as "nobody outside the EU can reach it", PostHog fails, and the
fallback applies. Supabase isn't clean on that reading either: [support is global](https://supabase.com/legal/privacy-resources/data-residency-and-transfers-faq).

### IP

[IP capture is off by default for new EU Cloud projects](https://posthog.com/docs/privacy/gdpr-compliance),
with a project setting to [discard it](https://posthog.com/docs/privacy/data-storage). GeoIP enrichment
can still see the IP before it's discarded, so it should be turned off too. The SDK does this with
`$geoip_disable`. Whether the raw API honours it isn't in the API docs **[unconfirmed]**, so it needs
checking on the first test event.

### Retention

The [free plan keeps events for 1 year](https://posthog.com/docs/data/events-retention), and data past
that ["may be" deleted](https://posthog.com/pricing). So relying on the default doesn't meet the rule.
But admins can [set a shorter window](https://posthog.com/docs/data/events-retention), at organization
or project level, and deletion runs at the **next monthly cleanup**. To hold "12 months at most", the
window must be **11 months**. Whether the free plan offers that value isn't stated ("each setting shows
the range of months you can choose from") **[unconfirmed]**. It takes a minute to check after signing up,
and it should be checked before committing.

### Setup, upkeep and paperwork

Pick the EU region when creating the organization ([PostHog's docs](https://posthog.com/docs/privacy)
say the region is chosen at that point), sign the DPA, set the retention window and privacy settings,
write the client, and build the funnels in the dashboard. Upkeep is a dashboard and an API that could change. It's a new
processor with a US parent.

---

## Curatr's own events table

### What it would take

This is what the brief asks to weigh honestly. I read the repo's migrations and Functions. Nothing like
this exists yet, but its pieces have precedents.

| Piece | Work | Precedent in the repo |
|---|---|---|
| Table with no Account column, RLS on and no policies | One migration | The `report` table and its limits |
| Edge Function with `verify_jwt = false`, a fixed list of event names and preset property values, refusing anything else | New Function and tests | `submit-web-report` has the same shape of parsing, tests and config |
| Global daily cap and per-install limit | SQL, `app_config` columns | `web_report_over_limit` |
| Daily job deleting rows older than 12 months | One `cron.schedule` line | `clear-old-reporter-ips` |
| Swift client with queue, batching and retries | New code. The same work as the PostHog route | `transcriptOutbox` |
| Reading results | SQL views for each funnel, run in Studio or by an agent | None. **No dashboard, no charts** |
| Deployment | Each change keeps the deployed Function and database level with `main` | The existing deploy routine |

The server work is several small PRs. The larger cost comes later: every new question is a SQL query,
every new event is a code and server change, and Kai depends on an agent or on writing SQL to see any
number at all.

### Traps

- **The session must not go with it.** `AuthSessionStore` holds one Supabase client, and calls like
  [`client.functions.invoke`](https://github.com/supabase/supabase-swift/blob/main/Sources/Supabase/SupabaseClient.swift)
  attach the signed-in token. That would send the ID alongside the Account, breaking a decided rule.
  Events need a separate `URLSession` call with only the publishable key.
- **The Function must be pinned.** Supabase says Functions [run in the region closest to the user](https://supabase.com/docs/guides/functions/regional-invocation)
  unless called with `x-region`. Without `x-region: eu-west-1`, an American's events would be handled in
  the US before reaching Ireland. The repo uses `x-region` nowhere, so **the existing `transcribe-audio`
  and `extract-entry` Functions aren't pinned either**, which matters for #197's transfers work.
- **Anyone can call it.** The publishable key ships in the app, so the endpoint is effectively public.
  Unlike `submit-web-report`, there's no Worker to keep a secret. Someone could fill the table with fake
  events. The caps limit the cost, but not the damage to the numbers. App Attest could help, but it
  would need the paid Apple team that's been deferred, and I didn't assess it.
- **The same database holds the Accounts.** A `first_entry_saved` event at 14:03:22 could be matched
  with an `entry` row created at 14:03:22. That breaks "never linked to an Account" in practice, even if
  nobody intends to do it. The fix is to round timestamps to the hour, as TelemetryDeck does, and keep a
  per-install sequence number for ordering.
- **Logs hold IPs.** The gateway logs [record the client IP](https://supabase.com/docs/guides/observability/log-field-reference),
  kept [7 days on Pro](https://supabase.com/pricing), next to the same IP's signed-in requests. Backups
  are kept 7 days too, so deleted rows outlast the 12 months by that much.

### What's good about it

No new processor, no new contract, no third-party code, no new country. Deletion at exactly 12 months.
Complete control of the ID and of what's accepted. Supabase's [DPA](https://supabase.com/legal/dpa) and
transfers are already in place. Its counterparty is Supabase Pte. Ltd in Singapore, and logs are
[stored in EU data centres](https://supabase.com/legal/privacy-resources/data-residency-and-transfers-faq),
with global support access.

---

## How each option follows the brief's rules

| Rule | TelemetryDeck | Aptabase | PostHog (capture API) | Own table |
|---|---|---|---|---|
| Random install ID, never with an Account ID | Yes, with `updateDefaultUserID` | **No install ID** | Yes | Yes, if it skips the signed-in client |
| New ID on sign-out and Account Deletion | Yes, but session stats carry over | **Can't reset the server's daily ID** | Yes | Yes |
| Removed when consent is withdrawn | Yes, for the ID. Its stats remain on the device unless cleared | Nothing persistent to remove | Yes | Yes |
| 12 months at most | **Not as published.** Ask in writing | **No. 5 years** | Yes, with an 11-month window **[unconfirmed on free plan]** | Yes, exactly |
| Opt-in, nothing before yes | Yes, don't start it until yes | Yes, don't start it until yes | Yes, no code runs | Yes, no code runs |
| Fixed events, preset properties | **Partly.** Curatr's are, but the SDK adds its own | Yes, apart from system properties | Yes | Yes, enforced on the server as well |
| Nothing from Debug or Simulator | Yes, with a build check | Yes, with a build check | Yes, with a build check | Yes, with a build check |

None of them can find one person's past events, which suits the brief's rule that Account Deletion
doesn't remove them. They expire instead.

---

## What each option can answer

These all assume the brief's rules: one install ID, opt-in only, and no Account link.

| Question | TelemetryDeck | Aptabase | PostHog | Own table |
|---|---|---|---|---|
| **Must:** do new Accounts reach a first saved Entry, and where do they drop off? | Yes, per install, but step order isn't checked | Roughly, by comparing event counts | Yes, [ordered, with a conversion window](https://posthog.com/docs/product-analytics/funnels) | Yes, through SQL |
| **Must:** which step of a Voice Entry do people abandon? | Yes, though repeat attempts blur it, as a funnel counts users who ever did both | Roughly. Counts mix several attempts | Yes, best fit | Yes, through SQL |
| **Must:** which paywall reason was shown before a purchase? | Yes, if the purchase event carries the reason | Yes, the same way | Yes, with [breakdowns](https://posthog.com/docs/product-analytics/funnels) by reason | Yes, through SQL |
| **Nice:** how much Starters and the map are used | Yes | Yes | Yes | Yes |
| **Nice:** do people stay subscribed? | Poorly, see below | No | Poorly | Poorly |

The paywall question is simple on all four if the purchase event itself carries a preset
`paywall_reason`. It depends on #249: today's `PaywallView` takes no reason. PostHog's
[anonymous events work in funnels](https://posthog.com/docs/data/anonymous-vs-identified-events), though
not in Lifecycle insights, cohorts or person filters. Whether its Retention insight counts them properly
is **[unconfirmed]**, but SQL can do it.

**Staying subscribed is better answered elsewhere.** Curatr's own subscription records and App Store
notifications see every subscriber, not just those who said yes, and don't break at sign-out.

### How far partial opt-in limits the answers

This applies equally to all four. It's a limit of the decision, not of a tool.

- **Only people who said yes appear, and they may differ from people who said no.** Rates will
  probably flatter the app, by an amount Curatr can't measure directly. Treat results as "among people
  who agreed".
- **Nothing before the choice is visible.** Asking straight after first sign-in means sign-up drop-off
  isn't in Usage Data at all.
- **Someone who says no leaves no trace,** so the opt-in rate must come from elsewhere: compare the
  count of `consent_given` events with the count of new Accounts in Supabase, as totals and never
  joined. If, for illustration, 1,000 new Accounts produce 400 yeses, every funnel describes those 400.
- **There's a useful check.** Curatr's own Supabase data can give the overall rate of new Accounts
  reaching a saved Entry, as a total. Comparing it with the opted-in rate shows roughly how skewed the
  opted-in group is. This works for that question only, and not for drop-off inside the app.
- **Small numbers.** At low launch volume, a step difference of a few people means little. Early
  results show large problems, not small ones.
- **Installs aren't people.** A new ID on sign-out means someone who signs back in looks new, and one
  person on two devices counts twice. A preset `account_is_new` property on the first event would keep
  returning people out of the new-Account funnel, without identifying them.

---

## Apple's definition of tracking

Apple [defines tracking](https://developer.apple.com/app-store/app-privacy-details/) as linking data
about a user or device with Third-Party Data for targeted advertising or advertising measurement, or
sharing it with a data broker. It adds that [an analytics SDK counts](https://developer.apple.com/app-store/user-privacy-and-data-use/)
if it repurposes data to target ads in other developers' apps, even if you don't use it for that, and
that developers answer for all the code in their apps. So the absence of an advertising SDK isn't enough
on its own.

| | Evidence | Reading |
|---|---|---|
| **PostHog** | [DPA](https://posthog.com/dpa): no selling, no use beyond providing the service. With no SDK, no third-party code in the app | No sign of tracking |
| **Aptabase** | [DPA](https://aptabase.com/legal/dpa) limits purpose. [SDK manifest](https://github.com/aptabase/aptabase-swift/blob/0.4.0/Sources/Aptabase/PrivacyInfo.xcprivacy) says no tracking | No sign of tracking |
| **TelemetryDeck** | SDK manifest says no tracking, and I found no sign of advertising use. But its [agreement](https://telemetrydeck.com/dpa/) gives Curatr no say over purposes, and it keeps data after an account closes, so nothing contractual rules out repurposing | No sign of tracking, but no contractual assurance. Ask in writing |
| **Own table** | No third party receives the data | Not tracking, as long as it's never shared with a data broker |

On that reading, no option needs an App Tracking Transparency prompt. That reading rests on vendors'
documents, and the label should be rechecked against whichever one Kai picks. Apple also
[forbids deriving data to uniquely identify a device](https://developer.apple.com/app-store/user-privacy-and-data-use/).
A random ID isn't that, but it's one more reason not to send TelemetryDeck's extra device properties if
they can be avoided.

---

## What each option adds to the paperwork

| | TelemetryDeck | Aptabase | PostHog | Own table |
|---|---|---|---|---|
| **New processor?** | It says it's not a processor at all. **Lawyer** | Yes, Technov Solutions SRL, plus Tinybird and AWS | Yes, PostHog, Inc., plus AWS, Modal, Wiz, Cloudflare | **No.** Supabase already |
| **Data leaves EU or UK?** | EU stored. No transfer claimed. UK to EU needs noting | EU only per DPA. UK to EU needs noting. Bunny **[unconfirmed]** | Stored in the EU, but US company, possible access from outside the EU, under DPA transfer terms | No new destination. Pin the Function. Same Supabase terms as now |
| **Privacy policy** | Name it, what's sent, 7 to 10 year problem unless resolved | Name it and what's sent, 5 year problem unless resolved | Name PostHog, what's sent, EU storage, access from outside, 12 months | Add Usage Data and 12 months, no new name |
| **Nutrition labels** | Product Interaction, plus an identifier. Other device data as declared | Product Interaction. An ID only if added | Product Interaction, Device ID probably, Purchase History if the purchase event says what was bought | Same as PostHog |
| **DPIA** | Must cover the role dispute and retention | Must cover the vendor and retention | Must cover the vendor, transfers and 16 and 17 year olds | Must cover keeping events in the same database as Accounts, public endpoint, 16 and 17 year olds |
| **Record of processing** | New entry. Recipient role unclear | New entry, new recipient | New entry, new recipient, transfers | New entry, existing recipient |

**All four,** whatever is chosen: the privacy policy's "no ad-tracking identifier" line stays true, but
its [list of processors](../legal/privacy-policy.md) changes for all but the own table. Its retention
section gains Usage Data, and it and `docs/operations/data-requests.md` must say that Curatr can't find
a person's past events and that they aren't removed by Account Deletion.

On the label: [Device ID](https://developer.apple.com/app-store/app-privacy-details/) means a "device-level
ID", which a random install ID seems closest to. [TelemetryDeck's guide](https://telemetrydeck.com/docs/articles/apple-app-privacy/)
and SDK manifest both use it for its default mode. Usage Data is "collected" in Apple's sense under
every option, even when a vendor calls it anonymous, because it leaves the device and is kept. And
**"linked" is the open question**: Apple's note that personal data under privacy law counts as linked means the answer
follows from the lawyer's view of the install ID, not from Curatr not holding an Account link.

---

## Questions for the lawyer

These are questions, not conclusions. #197 already asks about §25 TDDDG, UK device storage rules and not
being able to find past events. The rest are new, and go on #197 after Kai chooses.

1. **Is an install ID with its events personal data, for Curatr and for a vendor?** [EDPS v SRB (C-413/23 P)](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=celex%3A62023CJ0413) makes this depend on who holds what. The answer decides the Apple label, access and erasure duties, and whether TelemetryDeck's position can hold.
2. **Does consent remain needed, whatever the answer to 1?** [§ 25 TDDDG](https://www.gesetze-im-internet.de/ttdsg/__25.html) concerns storing or reading information on the device, and the [EDPB's guidelines on Art. 5(3)](https://www.edpb.europa.eu/system/files/documents/2024-10/edpb_guidelines_202302_technical_scope_art_53_eprivacydirective_v2_en_0.pdf) read "information" as broader than personal data. The UK has a [statistical-purposes exception with a right to object](https://www.legislation.gov.uk/uksi/2003/2426/schedule/A1), including conditions on sharing. The brief keeps the prompt unless told it's not needed.
3. **If TelemetryDeck remains in play: can Curatr accept a vendor that refuses processor status,** with analytics data kept after an account closes and no deletion schedule?
4. **If PostHog is chosen: are the DPA's transfer terms enough** for a US parent, possible staff access from outside the EU and Cloudflare in transit, under both EU and UK law? Does the privacy policy's wording need to go beyond "stored in the EU"?
5. **Accounts can belong to 16 and 17 year olds.** Is install-level funnel analysis "profiling" under the [Children's code, standard 12](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/12-profiling/), and does opt-in satisfy its "off by default" expectation? Does collecting this from under-18s need anything more?
6. **If the own table is chosen: does keeping events in the same database as Accounts** still count as keeping the means of attribution separate, with rounded timestamps and no Account column?
7. **Withdrawn consent:** events already sent stay until they expire, because they can't be found. Is that acceptable, and how must the consent screen say so?
8. **Does a DPIA need to be separate for this,** or can it extend the one on #188?

---

## Where the brief's rules bite

None of these stops a decision working. Each has a cost Kai may want to know.

- **"Sign-out clears the choice."** People who sign back in get asked again and look new. An `account_is_new` property handles the counting, and the consent screen needs a rule for showing at any sign-in with no choice stored, not just the first.
- **"Events are deleted after 12 months at most"** is the rule that actually separates the options, though it isn't one of the four hard limits. Promoting it to one would formally reject TelemetryDeck and Aptabase as published.
- **"Debug builds and the Simulator send nothing"** isn't what any vendor SDK does by default. All of them need Curatr's own check.
- **"Never linked to an Account"** isn't enough for Apple's "not linked to you" (see above), and in the own table it needs a deliberate design to stay true.

---

## What I could not verify

- **Whether PostHog's free plan lets you pick an 11-month window.** The docs say each setting shows its range. This could change the recommendation, and takes a minute to check after signing up.
- **PostHog:** whether raw API events honour `$geoip_disable`; whether its Retention insight counts anonymous events properly; the AI and internal tabs of its subprocessor table, which didn't render as text; whether ingestion passes through Cloudflare (one DNS lookup from one place).
- **TelemetryDeck:** whether 12-month deletion, including cold storage, is available at self-service prices (needs asking); its subprocessors (none published); whether its ingest API avoids the extra properties; how `sessionStatsEnabled = false` behaves. Monthly price comes from a comparison page, the annual from the plans page.
- **Aptabase:** whether retention can be shortened by asking; whether Bunny is a sub-processor; what its CSV export contains.
- **Supabase:** Curatr's plan isn't recorded in the repo, so I assumed Pro. The [October 2026 subprocessor PDF](https://supabase.com/legal/subprocessor-list/October-12-2026.pdf) wouldn't render here, so I know of its contents only from a search summary. The same goes for the log field page, which is JavaScript-rendered. The project's `eu-west-1` region comes from the brief and isn't in the repo.
- **ICO pages** blocked direct fetching (HTTP 403), so the Children's code link and the ICO's view of the statistical exception are known to me only through search summaries. The exception's text above is from legislation.gov.uk, which I did read. The Apple and legal readings should be confirmed by the lawyer.
- **No SDK was run.** Every statement about SDK behaviour comes from reading source. My Supabase row size and all event volumes are estimates.

---

## Recommendation

**Choose PostHog's EU Cloud, on the free plan, called through its capture API with no SDK in the app,
with an 11-month events window, IP capture and GeoIP off, AI features off and no person profiles.**

Check one thing before committing: that the free plan offers an 11-month window. If it doesn't, or if
the lawyer won't accept a US-parent processor, or if Kai reads "stored in the EU" as ruling out access
from outside it, **use Curatr's own events table instead**.

The reasons, most important first:

1. **It answers the must-answer questions best.** They're mostly funnel questions, and it's the only one of the three vendors whose funnels are per install, ordered in time and able to break down by reason. Those answers come without Curatr building anything to read them.
2. **It costs nothing and can't surprise.** Free to 1M events, 20 times the Launch assumption and twice the High one. With no card on file it stops rather than charges.
3. **The 12-month rule is a setting, not a negotiation.** TelemetryDeck and Aptabase each need a written exception to what they publish.
4. **Going without the SDK resolves its problems.** Its US default host, its automatic capture, its surviving `$device_id` and any chance of replay all stop being settings to get right, because no such code ships. That makes the hard limit on content true by construction and keeps the app's only package as `supabase-swift`.
5. **It offers a real processor contract.** Unlike TelemetryDeck's position, the DPA gives the lawyer and the DPIA something normal to work with.
6. **It suits "first thing to cut".** The client is the same work as the own table's, but there's no endpoint to protect, no job to schedule and no SQL to write for each question. If time runs short, a smaller piece of v1 is at risk.

What Kai gives up: a new processor with a US parent, and data that's stored in the EU but can be reached
from outside it. That has to go into the privacy policy, DPIA and record of processing, which the own
table would avoid. If simple paperwork matters more to Kai than a dashboard, the own table is a
reasonable choice, and it's the only option where the rules hold with no outside party. Its costs are
the public endpoint, the care needed to keep events apart from Accounts, and needing SQL for every number.

Kai makes the final choice.
