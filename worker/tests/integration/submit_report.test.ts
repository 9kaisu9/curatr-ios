// The Worker's real `submitReport` and `addReportEmail` against a real local Supabase project
// (`supabase start`, then `supabase db reset`, with `supabase functions serve` running from
// supabase/functions/.env.example): the handler tests fake them, so only this shows a Report
// reaches `submit_web_share_link_report` through `submit-web-report` with the visitor's IP, the
// email through the anonymous `add_report_email`, and that their answers map onto what the Report
// pages read.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3.4.7";
import { makeAddReportEmail, makeSubmitReport } from "../../src/supabase.ts";

/** Well-formed, but no List's. */
const DEAD_TOKEN = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";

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
// Locally, what supabase/functions/.env.example sets; not a secret.
const workerReportSecret = Deno.env.get("WORKER_REPORT_SECRET") ??
  "local-worker-report-secret";
const submitReport = makeSubmitReport(config, workerReportSecret);
const addReportEmail = makeAddReportEmail(config);

Deno.test({
  name:
    "a visitor with no Account reports a List's Entry through its Share Link, and leaves an email once",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId, entryId] = Array.from(
      { length: 3 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@report.test`})`;
    await sql`insert into list (id, account_id, name, visibility) values (${listId}, ${accountId}, 'Burgers of Berlin', 'public')`;
    await sql`insert into entry (id, list_id, name) values (${entryId}, ${listId}, 'Burgermeister')`;

    try {
      const [{ token }] =
        await sql`select token from share_link where list_id = ${listId}`;

      const outcome = await submitReport({
        token,
        entryId,
        category: "harassment",
        details: "Insults a named person.",
        reporterIp: "203.0.113.113",
      });
      assert(outcome.kind === "recorded", JSON.stringify(outcome));
      const reportId = outcome.reportId;
      const [stored] =
        await sql`select category::text, entry_id, subject_account_id, reporter_account_id, host(reporter_ip) as reporter_ip from report where id = ${reportId}`;
      assertEquals(stored, {
        category: "harassment",
        entry_id: entryId,
        subject_account_id: accountId,
        reporter_account_id: null,
        reporter_ip: "203.0.113.113",
      });

      assertEquals(
        await submitReport({
          token: DEAD_TOKEN,
          entryId: null,
          category: "other",
          details: "Nothing here.",
          reporterIp: "203.0.113.113",
        }),
        { kind: "dead_link" },
        "a dead token reports nothing",
      );

      assertEquals(await addReportEmail(reportId, "not an email"), "invalid");
      assertEquals(
        await addReportEmail(reportId, "reporter@example.com"),
        "added",
      );
      assertEquals(
        await addReportEmail(reportId, "someone-else@example.com"),
        "not_found",
        "an email once given can't be replaced",
      );
    } finally {
      await sql`delete from report where list_id = ${listId}`;
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});

Deno.test({
  name:
    "the sixth Report from one IP within the hour is dropped, while another IP's goes through",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId] = Array.from(
      { length: 2 },
      () => crypto.randomUUID(),
    );
    const sql = postgres(
      Deno.env.get("SUPABASE_DB_URL") ??
        "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
      { onnotice: () => {} },
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@report-limit.test`})`;
    await sql`insert into list (id, account_id, name, visibility) values (${listId}, ${accountId}, 'Reported often', 'public')`;
    // Unique to this run, so earlier runs' Reports don't count against it.
    const ip = `10.${randomOctet()}.${randomOctet()}.${randomOctet()}`;

    try {
      const [{ token }] =
        await sql`select token from share_link where list_id = ${listId}`;
      const report = (reporterIp: string) =>
        submitReport({
          token,
          entryId: null,
          category: "other",
          details: "Spam.",
          reporterIp,
        });
      for (let i = 1; i <= 5; i++) {
        assertEquals((await report(ip)).kind, "recorded", `Report ${i}`);
      }
      assertEquals(await report(ip), { kind: "dropped" });
      assertEquals(
        (await report(`10.${randomOctet()}.${randomOctet()}.1`)).kind,
        "recorded",
      );
      const [{ count }] =
        await sql`select count(*)::int from report where list_id = ${listId}`;
      assertEquals(count, 6);
    } finally {
      await sql`delete from report where list_id = ${listId}`;
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});

Deno.test({
  name:
    "without the Worker's secret, nobody records a Report: not through the Edge Function, nor the old RPC",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    await assertRejects(
      () =>
        makeSubmitReport(config, "guessed")({
          token: DEAD_TOKEN,
          entryId: null,
          category: "other",
          details: "Forged.",
          reporterIp: "203.0.113.1",
        }),
      Error,
      "401",
    );

    const direct = await fetch(
      `${config.supabaseUrl}/rest/v1/rpc/submit_share_link_report`,
      {
        method: "POST",
        headers: {
          apikey: config.publishableKey,
          "content-type": "application/json",
        },
        body: JSON.stringify({
          p_token: DEAD_TOKEN,
          p_entry_id: null,
          p_category: "other",
          p_details: "Direct.",
        }),
      },
    );
    const body = await direct.json();
    assert(
      direct.status === 401 || direct.status === 403 || direct.status === 404,
      `${direct.status} ${JSON.stringify(body)}`,
    );
    assert(body.code !== "CT010", "refused before the token is even looked at");
  },
});

function randomOctet(): number {
  return 1 + Math.floor(Math.random() * 254);
}
