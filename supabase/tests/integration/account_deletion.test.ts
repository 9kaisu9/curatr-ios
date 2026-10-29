// #95 end to end against a real local Supabase project (`supabase start`, then `supabase db
// reset`). pgTAP covers what requesting, returning and the sweep each do; only a real stack can
// show pg_cron actually firing the sweep, and GoTrue's own sign-in being what cancels a deletion.
//
//   deno test --allow-net --allow-env supabase/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import postgres from "npm:postgres@3.4.7";

const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
// Shared by both tests, so closed once they've all run rather than by either one.
globalThis.addEventListener("unload", () => sql.end());
const supabaseURL = Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321";
// What `supabase start` prints for every local project; not secrets.
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ??
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU";

const noSession = { auth: { persistSession: false, autoRefreshToken: false } };
const admin = createClient(supabaseURL, serviceRoleKey, noSession).auth.admin;

async function poll(attempt: () => Promise<boolean>, tries = 50) {
  for (let tried = 0; tried < tries; tried++) {
    if (await attempt()) return;
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new Error("timed out waiting");
}

async function isPending(accountId: string): Promise<boolean> {
  const [{ pending }] = await sql`
    select exists (select 1 from account_deletion where account_id = ${accountId}) as pending`;
  return pending;
}

Deno.test({
  name: "pg_cron fires the sweep, which deletes an Account whose window has closed",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId] = Array.from({ length: 2 }, () => crypto.randomUUID());
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@account-deletion.test`})`;
    await sql`insert into list (name, id, account_id) values ('List', ${listId}, ${accountId})`;
    await sql`insert into account_deletion (account_id, requested_at)
      values (${accountId}, now() - interval '30 days 1 minute')`;

    // The job as scheduled, but every second rather than hourly, so its firing can be waited for.
    const [{ schedule }] = await sql`select schedule from cron.job where jobname = 'sweep-account-deletions'`;
    await sql`select cron.alter_job(jobid, schedule := '1 seconds') from cron.job where jobname = 'sweep-account-deletions'`;

    try {
      await poll(async () => {
        const [{ gone }] = await sql`select not exists (select 1 from auth.users where id = ${accountId}) as gone`;
        return gone;
      }, 100);

      const [{ lists }] = await sql`select count(*)::int as lists from list where id = ${listId}`;
      assertEquals(lists, 0, "the Account's List went with it");
      const [{ succeeded }] = await sql`
        select count(*)::int as succeeded from cron.job_run_details d
        join cron.job j on j.jobid = d.jobid
        where j.jobname = 'sweep-account-deletions' and d.status = 'succeeded'`;
      assert(succeeded > 0, "the deletion came from the scheduled job");
    } finally {
      await sql`select cron.alter_job(jobid, schedule := ${schedule}) from cron.job where jobname = 'sweep-account-deletions'`;
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
    }
  },
});

Deno.test({
  name: "requesting deletion signs the Account out everywhere, and signing in again cancels it",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const email = `returning-${crypto.randomUUID()}@account-deletion.test`;
    const password = "curatr-local-dev";
    const { data: created, error: createError } = await admin.createUser({
      email,
      password,
      email_confirm: true,
    });
    if (createError) throw createError;
    const accountId = created.user.id;

    try {
      const elsewhere = createClient(supabaseURL, anonKey, noSession);
      const { error: elsewhereError } = await elsewhere.auth.signInWithPassword({ email, password });
      if (elsewhereError) throw elsewhereError;

      const here = createClient(supabaseURL, anonKey, noSession);
      const { error: signInError } = await here.auth.signInWithPassword({ email, password });
      if (signInError) throw signInError;

      const { data: closesAt, error: requestError } = await here.rpc("request_account_deletion");
      if (requestError) throw requestError;
      const days = (new Date(closesAt).getTime() - Date.now()) / 86_400_000;
      assert(days > 29.9 && days <= 30, `the window closes in 30 days, not ${days}`);
      assert(await isPending(accountId), "the deletion is pending");

      const { error: refreshError } = await elsewhere.auth.refreshSession();
      assert(refreshError, "another device can't carry on as the Account");
      assert(await isPending(accountId), "and failing to refresh doesn't count as returning");

      const { error: returnError } = await here.auth.signInWithPassword({ email, password });
      if (returnError) throw returnError;
      assertEquals(await isPending(accountId), false, "signing in again cancels the deletion");
    } finally {
      await admin.deleteUser(accountId);
    }
  },
});
