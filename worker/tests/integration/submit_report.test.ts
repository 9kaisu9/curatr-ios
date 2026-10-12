// The Worker's real `submitReport` and `addReportEmail` against a real local Supabase project
// (`supabase start`, then `supabase db reset`): the handler tests fake them, so only this shows the
// anonymous PostgREST calls reach `submit_share_link_report` and `add_report_email`, and that their
// answers map onto what the Report pages read.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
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
const submitReport = makeSubmitReport(config);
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

      const reportId = await submitReport({
        token,
        entryId,
        category: "harassment",
        details: "Insults a named person.",
      });
      assert(reportId);
      const [stored] =
        await sql`select category::text, entry_id, subject_account_id, reporter_account_id from report where id = ${reportId}`;
      assertEquals(stored, {
        category: "harassment",
        entry_id: entryId,
        subject_account_id: accountId,
        reporter_account_id: null,
      });

      assertEquals(
        await submitReport({
          token: DEAD_TOKEN,
          entryId: null,
          category: "other",
          details: "Nothing here.",
        }),
        null,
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
