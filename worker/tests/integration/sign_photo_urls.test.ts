// The Worker's real `signPhotoUrls` against a real local Supabase project (`supabase start`, then
// `supabase db reset`): the handler tests fake it, so only this shows the call reaches
// `sign-photo-urls` with the publishable key alone, and that the URLs it hands the page actually
// load from the project URL a browser can reach.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import postgres from "npm:postgres@3.4.7";
import { makeSignPhotoUrls } from "../../src/supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321";
const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
const signPhotoUrls = makeSignPhotoUrls({
  supabaseUrl,
  // What `supabase start` prints for every local project; not a secret.
  publishableKey: Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
});
const photoBucket = createClient(
  supabaseUrl,
  // What `supabase start` prints for every local project; not a secret. Only to put the bytes in
  // place, as the app would.
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU",
).storage.from("photo");

/** Storage keeps whatever bytes it's given; these only need to come back the same. */
const JPEG = new TextEncoder().encode("stand-in JPEG bytes");

Deno.test({
  name:
    "a Public List's live Photos sign to URLs that load from the project, and a deleted one stops loading",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [
      accountId,
      publicListId,
      privateListId,
      publicEntryId,
      privateEntryId,
    ] = Array.from({ length: 5 }, () => crypto.randomUUID());
    const [publicPhotoId, privatePhotoId] = Array.from(
      { length: 2 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@share.test`})`;
    await sql`insert into list (id, account_id, name, visibility) values
      (${publicListId}, ${accountId}, 'Burgers of Berlin', 'public'),
      (${privateListId}, ${accountId}, 'Secret burgers', 'private')`;
    await sql`insert into entry (id, list_id, name) values
      (${publicEntryId}, ${publicListId}, 'Burgermeister'),
      (${privateEntryId}, ${privateListId}, 'Hidden gem')`;
    await sql`insert into photo (id, entry_id) values
      (${publicPhotoId}, ${publicEntryId}),
      (${privatePhotoId}, ${privateEntryId})`;
    for (const id of [publicPhotoId, privatePhotoId]) {
      const { error } = await photoBucket.upload(id, JPEG, {
        contentType: "image/jpeg",
      });
      if (error) throw new Error(error.message);
    }

    try {
      const urls = await signPhotoUrls([publicPhotoId, privatePhotoId]);
      assertEquals(Object.keys(urls), [publicPhotoId], "Public only");

      const url = new URL(urls[publicPhotoId]);
      assertEquals(url.origin, new URL(supabaseUrl).origin);
      const loaded = await fetch(url);
      assertEquals(loaded.status, 200);
      assertEquals(new Uint8Array(await loaded.arrayBuffer()), JPEG);

      await sql`update photo set deleted_at = now() where id = ${publicPhotoId}`;
      assertEquals(await signPhotoUrls([publicPhotoId]), {}, "deleted");
      // ADR-0006: the bytes go within moments, so even the URL already handed out stops loading.
      let status = 200;
      for (let tries = 0; tries < 50 && status === 200; tries++) {
        await new Promise((resolve) => setTimeout(resolve, 200));
        const response = await fetch(url);
        await response.body?.cancel();
        status = response.status;
      }
      assert(status >= 400, `still loads: ${status}`);
    } finally {
      await photoBucket.remove([publicPhotoId, privatePhotoId]);
      await sql`delete from list where id in (${publicListId}, ${privateListId})`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});

Deno.test("signing Supabase can't answer throws, rather than passing for no Photos", async () => {
  const unreachable = makeSignPhotoUrls({
    supabaseUrl: "http://127.0.0.1:9",
    publishableKey: "anything",
  });
  let threw = false;
  try {
    await unreachable([crypto.randomUUID()]);
  } catch {
    threw = true;
  }
  assert(threw);
});
