// #112 end to end against a real local Supabase project (`supabase start`, then `supabase db
// reset`): an owner deleting a List takes every Photo's bytes, and its photo icon's, out of
// Storage (ADR-0006). pgTAP covers the cascade and the purge bookkeeping; only a real pg_net round
// trip can show the bytes actually going.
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
const photoBucket = createClient(
  Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU",
).storage.from("photo");

async function objectExists(photoId: string): Promise<boolean> {
  const { data, error } = await photoBucket.list("", { search: photoId });
  if (error) throw new Error(error.message);
  return data.some((object) => object.name === photoId);
}

async function upload(photoId: string) {
  const { error } = await photoBucket.upload(
    photoId,
    new Uint8Array([0xff, 0xd8, 0xff, 0xd9]),
    { contentType: "image/jpeg" },
  );
  if (error) throw new Error(error.message);
}

async function poll(attempt: () => Promise<boolean>) {
  for (let tries = 0; tries < 50; tries++) {
    if (await attempt()) return;
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new Error("timed out waiting");
}

Deno.test({
  name:
    "deleting a List takes every Photo's bytes and its photo icon's out of Storage",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId, entryId, photoId, iconId] = Array.from(
      { length: 5 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@delete-list.test`})`;
    await sql`insert into list (id, account_id, name, icon) values (
      ${listId}, ${accountId}, 'Doomed', ${sql.json({ kind: "photo", photo_id: iconId })})`;
    await sql`insert into entry (id, list_id, name) values (${entryId}, ${listId}, 'Padella')`;
    await sql`insert into photo (id, entry_id) values (${photoId}, ${entryId})`;

    try {
      await upload(photoId);
      await upload(iconId);
      assert(await objectExists(photoId), "the Photo's bytes were uploaded");
      assert(await objectExists(iconId), "the icon's bytes were uploaded");

      await sql.begin(async (tx) => {
        await tx`select set_config('role', 'authenticated', true)`;
        await tx`select set_config('request.jwt.claims', ${
          JSON.stringify({ sub: accountId, role: "authenticated" })
        }, true)`;
        await tx`select delete_list(${listId})`;
      });

      const [{ count }] =
        await sql`select count(*)::int from list where id = ${listId}`;
      assertEquals(count, 0, "the List is gone");

      await poll(async () => !(await objectExists(photoId)));
      await poll(async () => !(await objectExists(iconId)));
    } finally {
      await sql`delete from photo_purge where photo_id in (${photoId}, ${iconId})`;
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await photoBucket.remove([photoId, iconId]);
      await sql.end();
    }
  },
});
