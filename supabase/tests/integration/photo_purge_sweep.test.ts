// #102 end to end against a real local Supabase project (`supabase start`, then `supabase db
// reset`): a Photo purge whose Storage delete fails leaves the bytes behind, and
// `sweep_photo_purges` deletes them. pgTAP covers the bookkeeping; only a real pg_net round trip
// can show a failed delete being retried into a real one.
//
//   deno test --allow-net --allow-env supabase/tests/integration/
//
// The failure is forced by pointing the `project_url` Vault secret at a port nothing listens on,
// for just long enough to remove the Photo. pg_net bakes the URL into the request when it is
// queued, so the secret is restored straight after. The scheduled sweep is paused meanwhile, so
// the only sweeps are the test's own.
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

async function purge(photoId: string) {
  const [row] =
    await sql`select * from photo_purge where photo_id = ${photoId}`;
  return row;
}

/** pg_net's answer to the purge's latest request, once it has one. */
async function answer(photoId: string) {
  return await poll(async () => {
    const [response] = await sql`
      select r.status_code, r.error_msg from net._http_response r
      join photo_purge p on p.request_id = r.id
      where p.photo_id = ${photoId}`;
    return response;
  });
}

async function poll<T>(
  attempt: () => Promise<T | undefined | false>,
): Promise<T> {
  for (let tries = 0; tries < 50; tries++) {
    const result = await attempt();
    if (result) return result;
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new Error("timed out waiting");
}

Deno.test({
  name:
    "a purge whose Storage delete failed is retried by the sweep until the bytes are gone",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId, entryId, photoId] = Array.from(
      { length: 4 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@purge.test`})`;
    await sql`insert into list (name, id, account_id) values ('List', ${listId}, ${accountId})`;
    await sql`insert into entry (id, list_id, name) values (${entryId}, ${listId}, 'Padella')`;
    await sql`insert into photo (id, entry_id) values (${photoId}, ${entryId})`;
    await sql`select cron.alter_job(jobid, active := false) from cron.job where jobname = 'sweep-photo-purges'`;

    try {
      const { error } = await photoBucket.upload(
        photoId,
        new Uint8Array([0xff, 0xd8, 0xff, 0xd9]),
        {
          contentType: "image/jpeg",
        },
      );
      if (error) throw new Error(error.message);
      assert(await objectExists(photoId), "the bytes were uploaded");

      const [{ project_url: projectURL }] = await sql`
        select decrypted_secret as project_url from vault.decrypted_secrets where name = 'project_url'`;
      try {
        await sql`select vault.update_secret(id, 'http://127.0.0.1:9') from vault.secrets where name = 'project_url'`;
        await sql`update photo set deleted_at = now() where id = ${photoId}`;
      } finally {
        await sql`select vault.update_secret(id, ${projectURL}) from vault.secrets where name = 'project_url'`;
      }

      const failed = await answer(photoId);
      assert(failed.error_msg, "the purge's Storage delete failed");
      assert(
        await objectExists(photoId),
        "a failed purge leaves the bytes behind",
      );

      await sql`select sweep_photo_purges()`;
      const retried = await answer(photoId);
      assertEquals(retried.status_code, 200, "the retry reaches Storage");
      assertEquals((await purge(photoId)).attempts, 2);
      assertEquals(
        await objectExists(photoId),
        false,
        "the retry deletes the bytes",
      );

      await sql`select sweep_photo_purges()`;
      assert(
        (await purge(photoId)).done_at,
        "the next sweep marks the purge done",
      );
    } finally {
      await sql`delete from photo_purge where photo_id = ${photoId}`;
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await photoBucket.remove([photoId]);
      await sql`select cron.alter_job(jobid, active := true) from cron.job where jobname = 'sweep-photo-purges'`;
      await sql.end();
    }
  },
});
