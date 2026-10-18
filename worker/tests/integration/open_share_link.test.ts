// The Worker's real `openShareLink` against a real local Supabase project (`supabase start`, then
// `supabase db reset`): the handler tests fake it, so only this shows the PostgREST call, the
// anonymous key and `open_share_link`'s answers line up with what the page reads.
//
//   deno test --allow-net --allow-env worker/tests/integration/
import { assert, assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3.4.7";
import { makeOpenShareLink } from "../../src/supabase.ts";
import type { SharedList } from "../../src/types.ts";

/** Well-formed, but no List's. */
const DEAD_TOKEN = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";

const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
const openShareLink = makeOpenShareLink({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  publishableKey: Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
});

async function tokenFor(listId: string): Promise<string | undefined> {
  const [row] =
    await sql`select token from share_link where list_id = ${listId}`;
  return row?.token;
}

// Before the test below, which closes the connection.
Deno.test({
  name:
    "a Share Link carries each Entry's Place while the List uses Places, and none once it doesn't",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId, padellaId, spotId] = Array.from(
      { length: 4 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@share.test`})`;
    await sql`insert into list (id, account_id, name, visibility, places_enabled) values (${listId}, ${accountId}, 'Lunch spots', 'public', true)`;
    await sql`insert into entry (id, list_id, name, place_latitude, place_longitude, place_name, place_address)
      values (${padellaId}, ${listId}, 'Padella', 51.505, -0.0911, 'Padella', '6 Southwark St, London')`;
    await sql`insert into entry (id, list_id, name, place_latitude, place_longitude) values (${spotId}, ${listId}, 'Viewpoint', 46.5577, 8.5612)`;

    try {
      const token = await tokenFor(listId);
      assert(token);
      const placeOf = (list: SharedList | null, entryId: string) =>
        list?.entries.find((e) => e.id === entryId)?.place;

      const list = await openShareLink(token);
      assertEquals(list?.schema.places_enabled, true);
      assertEquals(placeOf(list, padellaId), {
        latitude: 51.505,
        longitude: -0.0911,
        name: "Padella",
        address: "6 Southwark St, London",
      });
      assertEquals(placeOf(list, spotId), {
        latitude: 46.5577,
        longitude: 8.5612,
        name: null,
        address: null,
      });

      await sql`update list set places_enabled = false where id = ${listId}`;
      const switchedOff = await openShareLink(token);
      assertEquals(switchedOff?.schema.places_enabled, false);
      assertEquals(
        placeOf(switchedOff, padellaId),
        null,
        "hidden, though still held",
      );
    } finally {
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
    }
  },
});

Deno.test({
  name:
    "a Share Link reaches its List anonymously only while it's the List's current, Public one",
  sanitizeOps: false,
  sanitizeResources: false,
  fn: async () => {
    const [accountId, listId, fieldId, entryId] = Array.from(
      { length: 4 },
      () => crypto.randomUUID(),
    );
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated', 'authenticated', ${`${accountId}@share.test`})`;
    await sql`insert into list (id, account_id, name, visibility) values (${listId}, ${accountId}, 'Burgers of Berlin', 'public')`;
    await sql`insert into field (id, list_id, type, name, position) values (${fieldId}, ${listId}, 'number', 'Price', 0)`;
    await sql`insert into entry (id, list_id, name, rating) values (${entryId}, ${listId}, 'Burgermeister', 8.5)`;
    await sql`insert into field_value (entry_id, field_id, number_value) values (${entryId}, ${fieldId}, 12.5)`;

    try {
      const token = await tokenFor(listId);
      assert(token, "going Public issued a Share Link");

      const list = await openShareLink(token);
      assert(list);
      assertEquals(list.details.name, "Burgers of Berlin");
      assertEquals(list.schema.fields.map((f) => [f.id, f.name, f.type]), [[
        fieldId,
        "Price",
        "number",
      ]]);
      assertEquals(list.entries.length, 1);
      assertEquals(list.entries[0].name, "Burgermeister");
      assertEquals(list.entries[0].rating, 8.5);
      assertEquals(list.entries[0].values[0].number_value, 12.5);

      assertEquals(
        await openShareLink(DEAD_TOKEN),
        null,
        "never issued",
      );

      await sql`update share_link set token = new_share_link_token() where list_id = ${listId}`;
      assertEquals(await openShareLink(token), null, "regenerated");

      const regenerated = await tokenFor(listId);
      assert(regenerated);
      await sql`update list set visibility = 'private' where id = ${listId}`;
      assertEquals(await openShareLink(regenerated), null, "set Private");
    } finally {
      await sql`delete from list where id = ${listId}`;
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});

Deno.test("a lookup Supabase can't answer throws, rather than passing for a dead link", async () => {
  const unreachable = makeOpenShareLink({
    supabaseUrl: "http://127.0.0.1:9",
    publishableKey: "anything",
  });
  let threw = false;
  try {
    await unreachable(DEAD_TOKEN);
  } catch {
    threw = true;
  }
  assert(threw);
});
