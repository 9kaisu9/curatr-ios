// The Worker's real `loadProfile` against a real local Supabase project (`supabase start`, then
// `supabase db reset`): the handler tests fake it, so only this shows the PostgREST call, the
// anonymous key and `load_profile`'s answers line up with what the Profile page reads.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3.4.7";
import { makeLoadProfile } from "../../src/supabase.ts";

const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
const loadProfile = makeLoadProfile({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  publishableKey: Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
});

Deno.test({
  name: "a Handle reaches its Profile anonymously, with its Public Lists only",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, publicListId, privateListId] = Array.from(
      { length: 3 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated',
        ${`${accountId}@profile.test`}, ${
      sql.json({ full_name: "Integration Tester" })
    })`;
    await sql`select create_profile(${accountId}::uuid, 'Integration Tester')`;
    const [{ handle }] =
      await sql`select handle from profile where account_id = ${accountId}`;
    await sql`insert into list (id, account_id, name, description, visibility)
      values (${publicListId}, ${accountId}, 'Burgers of Berlin', 'Best first', 'public'),
             (${privateListId}, ${accountId}, 'Secret', '', 'private')`;

    try {
      const profile = await loadProfile(handle.toUpperCase());
      assert(profile);
      assertEquals(profile.handle, handle);
      assertEquals(profile.display_name, "Integration Tester");
      assertEquals(profile.lists.map((l) => l.details.name), [
        "Burgers of Berlin",
      ]);
      assertEquals(profile.lists[0].details.description, "Best first");
      assertEquals(profile.lists[0].owner, null);
      const [{ token }] =
        await sql`select token from share_link where list_id = ${publicListId}`;
      assertEquals(profile.lists[0].share_token, token);

      assertEquals(await loadProfile("nobody_holds_this"), null);
    } finally {
      await sql`delete from list where account_id = ${accountId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});

Deno.test("a Profile lookup Supabase can't answer throws, rather than passing for a missing Handle", async () => {
  const unreachable = makeLoadProfile({
    supabaseUrl: "http://127.0.0.1:9",
    publishableKey: "anything",
  });
  let threw = false;
  try {
    await unreachable("kaisu");
  } catch {
    threw = true;
  }
  assert(threw);
});
