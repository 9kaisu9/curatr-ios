# What the release build needs

One list for submitting Curatr (#183): what each feature needs deployed or configured before it works
for someone who downloaded the app. State checked against the deployed project on 2026-12-24 (#299).

## By feature

| Feature | Needs | State |
|---|---|---|
| Everything | `CURATR_SUPABASE_URL` and `CURATR_SUPABASE_ANON_KEY` in `Curatr/Curatr/Supabase.xcconfig`; every migration pushed | Set; Release loads and saves on the deployed project |
| Sign in with Apple | The `com.apple.developer.applesignin` entitlement on a paid team; Apple enabled as a provider in Supabase Auth, with `io.curatr.Curatr` as its client id | **Open** (#97). It's Release's only way in |
| Voice Entry | `transcribe-audio` and `extract-entry`; secrets `ASSEMBLYAI_API_KEY` and `ANTHROPIC_API_KEY`; `app_config.voice_entry_trial_grant` (default 20) and `voice_entry_monthly_allowance` (100) | Deployed |
| Describe a List | `propose-list` and `transcribe-audio`; `ANTHROPIC_API_KEY`; `app_config.list_proposal_daily_limit` (10) | Deployed |
| Photos | The private `photo` bucket; Vault secrets `project_url` and `service_role_key`, without which deleting a Photo fails ('CT007'); the `sweep-photo-purges` cron job | Vault and cron not checked |
| Shared links' Photos | `sign-photo-urls`, without JWT verification | Deployed |
| Sharing on the web | The Worker, with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`; `app_config.grant_link_lifetime` (7 days) | Links are `curatr://` until #115 |
| https links opening the app | `getcuratr.app` and `app.getcuratr.app` on the Worker; `APP_LINK_ORIGIN` and `APP_STORE_ID` in `worker/wrangler.toml`; the Associated Domains entitlement on a paid team | **Open** (#115, #150) |
| Reports from the app | Migrations only | Deployed |
| Reporters' IP addresses | The `clear-old-reporter-ips` cron job, which deletes them after 30 days as the Privacy Policy promises | Not checked |
| Reports from the web | `submit-web-report`, without JWT verification; `WORKER_REPORT_SECRET` the same on it and the Worker; `REPORT_FORM_SECRET` on the Worker; `app_config.web_report_hourly_limit_per_ip` (5) and `web_report_daily_cap_per_subject` (50) | Function and its secret deployed; the Worker's not checked |
| Curatr Pro | `io.curatr.Curatr.subscription.monthly` and `.annual` in App Store Connect; `record-subscription`; `app-store-notifications`, without JWT verification, as the App Store Server Notifications URL; `app_config.list_limit` (5). Never set `APP_STORE_ALLOW_XCODE` on the deployed project | Functions deployed, `APP_STORE_ALLOW_XCODE` unset; products **open** (#197 §4). Until they exist the paywall says subscriptions aren't available |
| Spreadsheet Export and Import | Curatr Pro, and `app_config.entry_cap` (10,000) | Deployed |
| Account Deletion | The `sweep-account-deletions` cron job | Not checked |
| Terms of Use, Privacy Policy | Pages at `getcuratr.app/terms` and `/privacy`, linked from sign-in, the paywall and Your Data | **Open** (#177): the domain doesn't resolve, so those links are dead |
| Support | `support@getcuratr.app` receiving mail: data requests, complaints, appeals | **Open** (#177) |

## In the app itself

- **App icon.** `AppIcon.appiconset` has no image yet (#36). An upload without one is rejected.
- **Privacy manifest.** `Curatr/Curatr/PrivacyInfo.xcprivacy` declares `UserDefaults` and the data
  Curatr collects. The App Store privacy labels must say the same (#197 §4), so change both together,
  and add Usage Data when #254 ships.
- **Encryption.** `ITSAppUsesNonExemptEncryption` isn't set, so App Store Connect asks about encryption
  on every upload. It's Kai's declaration to make.
- **Version.** `Info.plist` is generated from `project.yml` but carries `1.0` (`1`) whatever
  `CURRENT_PROJECT_VERSION` says. Every upload needs a new build number: set `CFBundleVersion` under
  `info.properties` in `project.yml`.
- **Team ID.** `DEVELOPMENT_TEAM` in `project.yml` and `APPLE_APP_ID` in `worker/wrangler.toml` both hold
  `7Z98QB2JNZ`, the free team's. Check both once enrolled (#177).

## Checking a Release build before the paid team

Release only offers Sign in with Apple, which needs the paid team. On the Simulator, sign in with the
`Curatr Real Backend` scheme as a test Account, then install a Release build over it: the session is in
the Keychain and carries over. To see the offline states of a signed-in Account, install
over that a Release built with
`CURATR_SUPABASE_URL=https://<project-ref>.invalid`.
