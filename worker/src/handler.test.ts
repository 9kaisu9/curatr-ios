// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (ShareLinkDeps) with nothing to await; each test overrides only the fields it cares about.
import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { handleShareLinkRequest, type ShareLinkDeps } from "./handler.ts";
import type {
  SharedList,
  SharedListEntry,
  SharedListField,
  SharedListValue,
} from "./types.ts";

const TOKEN = "q8Zr3mKx_1-vYb2NcT0pLw9hUe4sJdAf";
/** Well-formed, but no List's. */
const DEAD_TOKEN = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";

function field(overrides: Partial<SharedListField>): SharedListField {
  return {
    id: crypto.randomUUID(),
    name: "Field",
    type: "text",
    position: 0,
    options: [],
    ...overrides,
  };
}

function entry(overrides: Partial<SharedListEntry>): SharedListEntry {
  return {
    id: crypto.randomUUID(),
    name: "Entry",
    rating: null,
    values: [],
    photos: [],
    ...overrides,
  };
}

function sharedList(overrides: Partial<SharedList> = {}): SharedList {
  return {
    list_id: crypto.randomUUID(),
    permission: "view",
    details: {
      name: "Burgers of Berlin",
      description: null,
      icon: null,
      visibility: "public",
    },
    schema: { rating_enabled: true, rating_required: false, fields: [] },
    entries: [],
    ...overrides,
  };
}

function fakeDeps(
  lists: Record<string, SharedList> = { [TOKEN]: sharedList() },
  overrides: Partial<ShareLinkDeps> = {},
): ShareLinkDeps & { opened: string[] } {
  const opened: string[] = [];
  return {
    openShareLink: async (token) => {
      opened.push(token);
      return lists[token] ?? null;
    },
    appStoreId: "6700000000",
    appleAppId: "7Z98QB2JNZ.io.curatr.Curatr",
    opened,
    ...overrides,
  };
}

/** The page's visible text, tags stripped and whitespace collapsed, so assertions read like what a
 * visitor sees rather than depending on markup. */
function textOf(html: string): string {
  return html
    .replace(/<head>[\s\S]*<\/head>/, " ")
    .replace(/<[^>]+>/g, " ")
    .replaceAll("&lt;", "<").replaceAll("&gt;", ">").replaceAll("&quot;", '"')
    .replaceAll("&#39;", "'").replaceAll("&amp;", "&")
    .replace(/\s+/g, " ")
    .trim();
}

function request(path: string, method = "GET"): Request {
  return new Request(`https://share.test${path}`, { method });
}

/** The live List page's HTML for `TOKEN`. */
async function pageHtml(deps: ShareLinkDeps): Promise<string> {
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    deps,
  );
  return await response.text();
}

Deno.test("a live Share Link renders its List's name and Entries", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      entries: [
        entry({ name: "Route 66 Steakhouse" }),
        entry({ name: "Burgermeister" }),
      ],
    }),
  });
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    deps,
  );
  assertEquals(response.status, 200);
  assertStringIncludes(
    response.headers.get("content-type") ?? "",
    "text/html",
  );
  const html = await response.text();
  assertStringIncludes(html, "Burgers of Berlin");
  assertStringIncludes(html, "Route 66 Steakhouse");
  assertStringIncludes(html, "Burgermeister");
  assertEquals(deps.opened, [TOKEN]);
  assert(html.indexOf("Route 66 Steakhouse") < html.indexOf("Burgermeister"));
});

Deno.test("every dead link answers the same 404, whatever the cause", async () => {
  const deps = fakeDeps();
  const revoked = await handleShareLinkRequest(
    request(`/share/${DEAD_TOKEN}`),
    deps,
  );
  const malformed = await handleShareLinkRequest(
    request("/share/not%20a%20token"),
    deps,
  );
  const extraSegment = await handleShareLinkRequest(
    request(`/share/${TOKEN}/more`),
    deps,
  );
  const unknownPath = await handleShareLinkRequest(request("/lists/42"), deps);
  const root = await handleShareLinkRequest(request("/"), deps);

  const bodies = [];
  for (
    const response of [revoked, malformed, extraSegment, unknownPath, root]
  ) {
    assertEquals(response.status, 404);
    assertStringIncludes(
      response.headers.get("content-type") ?? "",
      "text/html",
    );
    bodies.push(await response.text());
  }
  assertEquals(new Set(bodies).size, 1);
  // Only a well-formed token is worth asking Postgres about.
  assertEquals(deps.opened, [DEAD_TOKEN]);
});

Deno.test("the page is never cached, never indexed and runs no script, dead or alive", async () => {
  const deps = fakeDeps();
  for (
    const path of [`/share/${TOKEN}`, `/share/${DEAD_TOKEN}`]
  ) {
    const response = await handleShareLinkRequest(request(path), deps);
    assertEquals(response.headers.get("cache-control"), "no-store", path);
    assertEquals(
      response.headers.get("x-robots-tag"),
      "noindex, nofollow",
      path,
    );
    // The token is the whole secret, so it mustn't ride along to the App Store in a Referer.
    assertEquals(
      response.headers.get("referrer-policy"),
      "no-referrer",
      path,
    );
    assertStringIncludes(
      response.headers.get("content-security-policy") ?? "",
      "script-src 'none'",
    );
    const html = await response.text();
    assertStringIncludes(
      html,
      `<meta name="robots" content="noindex, nofollow">`,
    );
    assert(!/<script/i.test(html), path);
  }
});

Deno.test("an Entry shows its Rating and every Field value, in Schema order", async () => {
  const cuisine = field({
    name: "Cuisine",
    type: "single_select",
    position: 0,
    options: [
      { id: crypto.randomUUID(), name: "Thai", retired: false },
      { id: crypto.randomUUID(), name: "Fusion", retired: true },
    ],
  });
  const extras = field({
    name: "Extras",
    type: "multi_select",
    position: 1,
    options: [
      { id: crypto.randomUUID(), name: "Fries", retired: false },
      { id: crypto.randomUUID(), name: "Shake", retired: false },
    ],
  });
  const price = field({ name: "Price", type: "number", position: 2 });
  const visited = field({ name: "Visited", type: "date", position: 3 });
  const vegan = field({ name: "Vegan options", type: "boolean", position: 4 });
  const notes = field({ name: "Notes", type: "text", position: 5 });
  const value = (
    f: SharedListField,
    v: Partial<SharedListValue>,
  ): SharedListValue => ({
    field_id: f.id,
    type: f.type,
    field_option_id: null,
    text_value: null,
    number_value: null,
    date_value: null,
    boolean_value: null,
    ...v,
  });

  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: true,
        rating_required: false,
        fields: [cuisine, extras, price, visited, vegan, notes],
      },
      entries: [
        entry({
          name: "Route 66 Steakhouse",
          rating: 8,
          values: [
            value(cuisine, { field_option_id: cuisine.options[1].id }),
            value(extras, { field_option_id: extras.options[0].id }),
            value(extras, { field_option_id: extras.options[1].id }),
            value(price, { number_value: 12.5 }),
            value(visited, { date_value: "2026-03-01" }),
            value(vegan, { boolean_value: false }),
            value(notes, { text_value: "Ask for the <secret> sauce" }),
          ],
        }),
        entry({ name: "Burgermeister", rating: 0 }),
        entry({ name: "Curry 36", rating: null }),
      ],
    }),
  });
  const html = await pageHtml(deps);
  const text = textOf(html);

  assertStringIncludes(
    text,
    "Route 66 Steakhouse 8.0 Cuisine Fusion Extras Fries, Shake Price 12.5 " +
      "Visited 1 Mar 2026 Vegan options No Notes Ask for the <secret> sauce",
  );
  // Zero is a real Rating; unrated is a different state, and shows no number at all.
  assertStringIncludes(text, "Burgermeister 0.0");
  assertStringIncludes(text, "Curry 36 Unrated");
  // User text is escaped, never markup.
  assert(!html.includes("<secret>"));
});

Deno.test("a List that has turned Ratings off shows none, though its Entries still hold them", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: { rating_enabled: false, rating_required: false, fields: [] },
      entries: [entry({ name: "Route 66 Steakhouse", rating: 7.5 })],
    }),
  });
  const text = textOf(
    await pageHtml(deps),
  );
  assertStringIncludes(text, "Route 66 Steakhouse");
  assert(!text.includes("7.5"));
});

Deno.test("a long List shows only its newest 200 Entries, and says so", async () => {
  const entries = Array.from(
    { length: 250 },
    (_, i) => entry({ name: `Entry number ${i + 1}` }),
  );
  const deps = fakeDeps({ [TOKEN]: sharedList({ entries }) });
  const text = textOf(
    await pageHtml(deps),
  );
  assertStringIncludes(text, "Entry number 200 ");
  assert(!text.includes("Entry number 201 "));
  assertStringIncludes(text, "The newest 200 of 250 Entries");
});

Deno.test("Watching means the app: a Watch link and the App Store banner, never a web sign-up", async () => {
  const deps = fakeDeps();
  const html = await pageHtml(deps);
  assertStringIncludes(html, `href="/watch/${TOKEN}"`);
  assertStringIncludes(textOf(html), "Watch in the Curatr app");
  assertStringIncludes(
    html,
    `<meta name="apple-itunes-app" content="app-id=6700000000, app-argument=https://share.test/watch/${TOKEN}">`,
  );
  assert(!/<form|<input|sign up|sign-up|create an account/i.test(html));
});

Deno.test("a Watch link the app didn't take goes to the App Store, without looking the List up", async () => {
  const deps = fakeDeps();
  const response = await handleShareLinkRequest(
    request(`/watch/${TOKEN}`),
    deps,
  );
  assertEquals(response.status, 302);
  assertEquals(
    response.headers.get("location"),
    "https://apps.apple.com/app/id6700000000",
  );
  assertEquals(response.headers.get("cache-control"), "no-store");
  assertEquals(deps.opened, []);

  const malformed = await handleShareLinkRequest(request("/watch/nope"), deps);
  assertEquals(malformed.status, 404);
});

Deno.test("before Curatr is on the App Store, there's no banner and the Watch link says so", async () => {
  const deps = fakeDeps(undefined, { appStoreId: null });
  const html = await pageHtml(deps);
  assert(!html.includes("apple-itunes-app"));
  assertStringIncludes(html, `href="/watch/${TOKEN}"`);

  const watch = await handleShareLinkRequest(request(`/watch/${TOKEN}`), deps);
  assertEquals(watch.status, 200);
  assertStringIncludes(
    textOf(await watch.text()),
    "isn't on the App Store yet",
  );
});

Deno.test("the app may claim Share and Watch links, through apple-app-site-association", async () => {
  const response = await handleShareLinkRequest(
    request("/.well-known/apple-app-site-association"),
    fakeDeps(),
  );
  assertEquals(response.status, 200);
  assertEquals(response.headers.get("content-type"), "application/json");
  assertEquals(await response.json(), {
    applinks: {
      details: [{
        appIDs: ["7Z98QB2JNZ.io.curatr.Curatr"],
        components: [{ "/": "/share/*" }, { "/": "/watch/*" }],
      }],
    },
  });
});

Deno.test("a link preview names the List but never shows a Photo", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      entries: [
        entry({
          photos: [{ id: crypto.randomUUID(), field_id: null, position: 0 }],
        }),
      ],
    }),
  });
  const html = await pageHtml(deps);
  assertStringIncludes(
    html,
    `<meta property="og:title" content="Burgers of Berlin">`,
  );
  assert(!/og:image|twitter:image/.test(html));
});

Deno.test("a failed lookup is a server error, never mistaken for a dead link", async () => {
  const deps = fakeDeps(undefined, {
    openShareLink: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    deps,
  );
  assertEquals(response.status, 500);
  assertEquals(response.headers.get("cache-control"), "no-store");
  assert(!(await response.text()).includes("db down"));
});

Deno.test("only GET and HEAD are answered", async () => {
  const deps = fakeDeps();
  const head = await handleShareLinkRequest(
    request(`/share/${TOKEN}`, "HEAD"),
    deps,
  );
  assertEquals(head.status, 200);
  const post = await handleShareLinkRequest(
    request(`/share/${TOKEN}`, "POST"),
    deps,
  );
  assertEquals(post.status, 405);
  assertEquals(post.headers.get("allow"), "GET, HEAD");
  assertEquals(deps.opened, [TOKEN]);
});
