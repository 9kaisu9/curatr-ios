// The Worker's real `submitProfileReport` against a real local Supabase project (`supabase start`,
// then `supabase db reset`, with `supabase functions serve` running from
// supabase/functions/.env.example): the handler tests fake it, so only this shows a Report reaches
// `submit_web_profile_report` through `submit-web-report` with the visitor's IP, and that its
// answers map onto what the Report pages read.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3.4.7";
import { makeSubmitProfileReport } from "../../src/supabase.ts";

const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
const config = {
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  publishableKey: Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
};
const submitProfileReport = makeSubmitProfileReport(
  config,
  // Locally, what supabase/functions/.env.example sets; not a secret.
  Deno.env.get("WORKER_REPORT_SECRET") ?? "local-worker-report-secret",
);

Deno.test({
  name:
    "a visitor with no Account reports a Profile by its Handle, with no List or Entry",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const accountId = crypto.randomUUID();
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@profile-report.test`})`;
    await sql`select create_profile(${accountId}::uuid, 'Reported Tester')`;
    const [{ handle }] =
      await sql`select handle from profile where account_id = ${accountId}`;

    try {
      const outcome = await submitProfileReport({
        handle: handle.toUpperCase(),
        category: "harassment",
        details: "The display name is a slur.",
        reporterIp: "2001:db8::113",
      });
      assert(outcome.kind === "recorded", JSON.stringify(outcome));
      const [stored] =
        await sql`select category::text, list_id, entry_id, subject_account_id, reporter_account_id, host(reporter_ip) as reporter_ip from report where id = ${outcome.reportId}`;
      assertEquals(stored, {
        category: "harassment",
        list_id: null,
        entry_id: null,
        subject_account_id: accountId,
        reporter_account_id: null,
        reporter_ip: "2001:db8::113",
      });

      assertEquals(
        await submitProfileReport({
          handle: "nobody_holds_this",
          category: "other",
          details: "Nothing here.",
          reporterIp: "2001:db8::113",
        }),
        { kind: "dead_link" },
        "a Handle no Account holds reports nothing",
      );

      const direct = await fetch(
        `${config.supabaseUrl}/rest/v1/rpc/submit_profile_report`,
        {
          method: "POST",
          headers: {
            apikey: config.publishableKey,
            "content-type": "application/json",
          },
          body: JSON.stringify({
            p_handle: handle,
            p_category: "other",
            p_details: "Direct.",
          }),
        },
      );
      await direct.body?.cancel();
      assert(!direct.ok, "a visitor can't report a Profile directly");
      const [{ count }] =
        await sql`select count(*)::int from report where subject_account_id = ${accountId}`;
      assertEquals(count, 1);
    } finally {
      await sql`delete from report where subject_account_id = ${accountId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});
