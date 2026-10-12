// The Worker's real `submitProfileReport` against a real local Supabase project (`supabase start`,
// then `supabase db reset`): the handler tests fake it, so only this shows the anonymous PostgREST
// call reaches `submit_profile_report`, and that its answers map onto what the Report pages read.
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
const submitProfileReport = makeSubmitProfileReport({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  publishableKey: Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
});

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
      const reportId = await submitProfileReport({
        handle: handle.toUpperCase(),
        category: "harassment",
        details: "The display name is a slur.",
      });
      assert(reportId);
      const [stored] =
        await sql`select category::text, list_id, entry_id, subject_account_id, reporter_account_id from report where id = ${reportId}`;
      assertEquals(stored, {
        category: "harassment",
        list_id: null,
        entry_id: null,
        subject_account_id: accountId,
        reporter_account_id: null,
      });

      assertEquals(
        await submitProfileReport({
          handle: "nobody_holds_this",
          category: "other",
          details: "Nothing here.",
        }),
        null,
        "a Handle no Account holds reports nothing",
      );
    } finally {
      await sql`delete from report where subject_account_id = ${accountId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});
