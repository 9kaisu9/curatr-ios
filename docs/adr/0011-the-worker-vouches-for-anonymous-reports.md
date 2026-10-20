# The Worker vouches for anonymous Reports, with a secret of its own

The Share Link Worker reads Supabase with the public, publishable key only. Every function it
calls decides for itself what an anonymous visitor may have, so the Worker borrows nobody's
access. #113 makes one exception. An anonymous web **Report**, whether a Share Link's (on a List or
an Entry) or a Profile's, now enters only through the `submit-web-report` Edge Function, and only
the Worker may call it. The Worker proves itself with a secret it shares with that function,
`WORKER_REPORT_SECRET`. `submit_share_link_report` and `submit_profile_report` no longer answer
`anon`.

## Why

#24's resolution promised spam control on Reports sent with no Account: a per-IP rate limit, a
daily cap per Share Link token, dropping a Report against a page its sender never fetched, and
keeping the reporter's IP for 30 days. The privacy policy already says we delete that IP after 30
days. All of it depends on an IP we can trust, and only the Worker has one: Cloudflare sets
`CF-Connecting-IP` and overwrites any value the visitor sent. While the report RPCs answered `anon`,
anyone with the publishable key, which ships in the app, could call them directly, as often as
they liked, naming any IP they chose. A rule that keeps the Worker keyless can't make that IP
trustworthy.

## Considered options

- **Keep the anonymous RPCs, with an IP parameter.** Rejected: the caller supplies the IP, so a
  direct caller can forge it, and limits on it can be dodged by naming a new one each time.
- **Give the Worker the service-role key.** Rejected: one leaked Worker secret would then open the
  whole database.
- **A secret shared with one Edge Function (chosen).** The secret opens exactly one thing:
  recording a web Report with the IP the Worker vouches for. The Edge Function records it as
  service_role through `submit_web_share_link_report` or `submit_web_profile_report`, which no one
  else may call, and those functions apply the limits.

The "did this visitor fetch the page" check is a form token, not a log. The Worker signs the
Report form it serves with an HMAC under a second secret, `REPORT_FORM_SECRET`, covering the
subject (the Share Link token and Entry, or the Handle), the visitor's IP and the time. It sends a
Report on only if the token matches the same subject and IP and is under a day old. Nothing is
stored, and the token never leaves the Worker's own form-and-post round trip.

## Consequences

- The Worker holds two secrets, set with `wrangler secret put`, and Supabase holds one (`supabase
  secrets set WORKER_REPORT_SECRET`). Nothing is accepted unchecked when one is missing. Without
  `REPORT_FORM_SECRET`, every web Report is quietly dropped. Without a matching
  `WORKER_REPORT_SECRET` on both sides, the Edge Function refuses the Worker, and every web Report
  shows the error page. That failure is loud on purpose, because it is a misconfiguration, not
  abuse.
- A Report dropped for a bad form token or a limit looks exactly like one that arrived: the visitor
  is shown the usual confirmation, under an id no Report has. Bots learn nothing. A person who
  trips a limit learns nothing either, and support@curatr.io stays open to them.
- Reading stays keyless: Share Link pages, Profiles and Photo signing still use the publishable
  key only. `add_report_email` still answers `anon`, because it can only add an address to a Report
  under a day old, by an id only its sender has seen.
- In the app, signed-in Reports are unchanged and unlimited: an Account is its own rate limit,
  and Quarantine is the remedy for abusing it.
- The limits live in `app_config` (`web_report_hourly_limit_per_ip`, 5;
  `web_report_daily_cap_per_subject`, 50), so changing them is one UPDATE.
- `report.reporter_ip` is set only on web Reports, and the `clear-old-reporter-ips` pg_cron job
  clears it after 30 days. Like every other `report` column, only operators can read it.
