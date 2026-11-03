# Usage Data goes to PostHog with no SDK, and never names an Account

To learn where new Accounts drop off, which step of a Voice Entry people abandon and which paywall reason comes before a purchase, #247 chose **PostHog's EU Cloud on its free plan, called directly through its capture API, with no SDK in the app**. Usage Data means what the app reports about what happened in it, never what it was about. We skip the SDK because it defaults to the US host, captures automatically and keeps a device ID that `reset()` doesn't delete, which would outlive sign-out and withdrawn consent. A small client of our own can't capture anything we didn't list, and `supabase-swift` stays the only package.

## Rules

- **Opt-in:** nothing is sent until the person says yes, separately from Voice Entry's consent. Yes and No are equally prominent, asked straight after sign-in whenever no choice is stored, and changeable from Your Data.
- **Linking:** events link within one install by a random ID, never sent alongside an Account ID. A new ID is created on sign-out and Account Deletion, and it's removed if consent is withdrawn. Sign-out also clears the choice.
- **Retention:** 11-month events window, because PostHog deletes at a monthly cleanup and the limit is 12 months. Curatr can't find a person's past events, so Account Deletion doesn't remove them, and they stay unlinked until they expire.
- **Settings:** IP capture, GeoIP, session replay, AI features and person profiles are off.
- **Builds:** Debug builds and the Simulator send nothing.
- **Reach:** the app only. Share Link pages and crash reporting are out.

## What may be sent

A fixed list in code, where every property takes preset values and nothing takes free text. Adding to it means changing this ADR.

| Event | Properties |
|---|---|
| `consent_given` | |
| `list_created` | `source`: starter, blank |
| `voice_entry_started` | |
| `voice_entry_recorded` | |
| `voice_entry_proposed` | |
| `voice_entry_failed` | `stage`: recording, transcription, extraction |
| `entry_saved` | `source`: voice, manual |
| `paywall_shown` | `paywall_reason` |
| `subscription_purchased` | `paywall_reason` |
| `list_map_opened` | |

Every event also carries `app_version` and `account_is_new`, so people signing back in stay out of the new-Account funnel. The purchase event doesn't say which plan was bought, because Curatr's subscription records already do.

## What may never be sent

Entry or List names, transcripts, Field values, Options, Places, coordinates, photos, Handles, display names, email addresses, Account IDs, or anything else a person wrote.

## Considered Options

- **Curatr's own events table in Supabase.** The fallback. It adds no processor, but needs a public endpoint to protect and SQL for every number, and it keeps events in the same database as Accounts, where timestamps could re-link them. We switch to it if the free plan has no 11-month window, or if the lawyer won't accept a processor with a US parent.
- **TelemetryDeck.** Rejected: its docs say it has no schedule to delete cold-storage events, and its agreement says it isn't a processor.
- **Aptabase.** Rejected: it keeps data for up to 5 years and has no install-level ID or funnels.
- **No new tool.** Rejected: Curatr's own data can't show what happens before something is saved.

## Consequences

PostHog is a new processor with a US parent. Data is stored in Germany, but PostHog's staff and some subprocessors may reach it from outside the EU, so the privacy policy can't simply say it stays in the EU.

Results only describe people who said yes, and nothing before the question is visible, so rates should be read as "among people who agreed".

Comparisons are in [`docs/research/usage-data-analytics.md`](https://github.com/9kaisu9/stelli-ios/blob/kaisu/research/usage-data-analytics/docs/research/usage-data-analytics.md), on its own branch.
