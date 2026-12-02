// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (ShareLinkDeps) with nothing to await; each test overrides only the fields it cares about.
import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import {
  handleShareLinkRequest,
  type ReportOutcome,
  type ShareLinkDeps,
  type SubmittedIntimateImageReport,
  type SubmittedProfileReport,
  type SubmittedReport,
} from "./handler.ts";
import { FORM_TOKEN_LIFETIME_SECONDS } from "./form_token.ts";
import { escapeHtml } from "./render.ts";
import type {
  Profile,
  ProfileList,
  SharedList,
  SharedListEntry,
  SharedListField,
  SharedListPhoto,
  SharedListPlace,
  SharedListValue,
} from "./types.ts";

const TOKEN = "q8Zr3mKx_1-vYb2NcT0pLw9hUe4sJdAf";
const ROUTE_66_ID = "3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c";
const CURRY_ID = "8a7b6c5d-4e3f-4a1b-8c9d-0e1f2a3b4c5d";
/** Well-formed, but no List's. */
const DEAD_TOKEN = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
/** What the fake `submitReport` answers. */
const REPORT_ID = "0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d";
/** The visitor's address, as Cloudflare hands it over in `CF-Connecting-IP`. */
const VISITOR_IP = "203.0.113.7";
/** An address the fake limits have already heard from too often. */
const NOISY_IP = "198.51.100.66";
/** The Worker's own key for Report forms' tokens. */
const FORM_SECRET = "report-form-secret-for-tests";
/** When every request in these tests arrives, unless a test moves the clock. */
const NOW = new Date("2026-10-20T12:00:00Z");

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
    place: null,
    favorite: false,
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
    owner: null,
    schema: {
      rating_enabled: true,
      rating_required: false,
      places_enabled: false,
      places_required: false,
      fields: [],
    },
    entries: [],
    ...overrides,
  };
}

function profileList(overrides: Partial<ProfileList> = {}): ProfileList {
  return {
    list_id: crypto.randomUUID(),
    share_token: TOKEN,
    details: { name: "Burgers of Berlin", description: null, icon: null },
    owner: null,
    ...overrides,
  };
}

function profile(overrides: Partial<Profile> = {}): Profile {
  return {
    handle: "kaisu",
    display_name: "Kai Su",
    bio: null,
    picture_photo_id: null,
    lists: [],
    ...overrides,
  };
}

/** Where the fake signer's URLs point: the Supabase project's origin, as the page's CSP names it. */
const PHOTO_ORIGIN = "https://storage.test";

function signedUrl(photoId: string): string {
  return `${PHOTO_ORIGIN}/storage/v1/object/sign/photo/${photoId}?token=t`;
}

function fakeDeps(
  lists: Record<string, SharedList> = { [TOKEN]: sharedList() },
  overrides: Partial<ShareLinkDeps> = {},
  profiles: Record<string, Profile> = { kaisu: profile() },
): ShareLinkDeps & {
  opened: string[];
  signed: string[][];
  /** The Share Link token each signing was asked on the strength of, or null for none. */
  signedWith: (string | null)[];
  loadedProfiles: string[];
  reports: SubmittedReport[];
  profileReports: SubmittedProfileReport[];
  intimateImageReports: SubmittedIntimateImageReport[];
  emails: [string, string][];
} {
  const opened: string[] = [];
  const signed: string[][] = [];
  const signedWith: (string | null)[] = [];
  const loadedProfiles: string[] = [];
  const reports: SubmittedReport[] = [];
  const profileReports: SubmittedProfileReport[] = [];
  const intimateImageReports: SubmittedIntimateImageReport[] = [];
  const emails: [string, string][] = [];
  return {
    openShareLink: async (token) => {
      opened.push(token);
      return lists[token] ?? null;
    },
    // As `load_profile` answers: whatever the case of the address.
    loadProfile: async (handle) => {
      loadedProfiles.push(handle);
      return profiles[handle.toLowerCase()] ?? null;
    },
    signPhotoUrls: async (photoIds, token) => {
      signed.push(photoIds);
      signedWith.push(token);
      return Object.fromEntries(photoIds.map((id) => [id, signedUrl(id)]));
    },
    // As `submit-web-report` answers a Share Link's Report: its id while the token reaches a List
    // holding the Entry, else the dead link -- unless a limit drops it.
    submitReport: async (report): Promise<ReportOutcome> => {
      const list = lists[report.token];
      if (
        list === undefined ||
        (report.entryId !== null &&
          !list.entries.some((e) => e.id === report.entryId))
      ) return { kind: "dead_link" };
      if (report.reporterIp === NOISY_IP) return { kind: "dropped" };
      reports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    // As `submit-web-report` answers a Profile's: its id while an Account holds the Handle, in any
    // case, else the dead link -- unless a limit drops it.
    submitProfileReport: async (report): Promise<ReportOutcome> => {
      if (profiles[report.handle.toLowerCase()] === undefined) {
        return { kind: "dead_link" };
      }
      if (report.reporterIp === NOISY_IP) return { kind: "dropped" };
      profileReports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    // As `submit-web-report` answers an intimate image Report: never dropped, the dead link for an
    // Entry its List doesn't hold, and invalid for an address the database won't take.
    submitIntimateImageReport: async (report): Promise<ReportOutcome> => {
      const list = lists[report.token];
      if (list === undefined || !list.entries.some((e) => e.id === report.entryId)) {
        return { kind: "dead_link" };
      }
      if (!report.email.includes("@")) {
        return { kind: "invalid", message: "that is not an email address" };
      }
      intimateImageReports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    // As `add_report_email` answers.
    addReportEmail: async (reportId, email) => {
      if (!email.includes("@")) return "invalid";
      if (reportId !== REPORT_ID) return "not_found";
      emails.push([reportId, email]);
      return "added";
    },
    reportFormSecret: FORM_SECRET,
    now: () => NOW,
    photoOrigin: PHOTO_ORIGIN,
    appStoreId: "6700000000",
    appleAppId: "7Z98QB2JNZ.io.curatr.Curatr",
    appLinkOrigin: null,
    opened,
    signed,
    signedWith,
    loadedProfiles,
    reports,
    profileReports,
    intimateImageReports,
    emails,
    ...overrides,
  };
}

function photo(fieldId: string | null, position: number): SharedListPhoto {
  return { id: crypto.randomUUID(), field_id: fieldId, position };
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

function request(
  path: string,
  method = "GET",
  origin = "https://share.test",
  ip: string | null = VISITOR_IP,
): Request {
  return new Request(`${origin}${path}`, {
    method,
    headers: ip === null ? {} : { "cf-connecting-ip": ip },
  });
}

/** The second subdomain the Watch link is served from, so iOS hands its tap to the app (#108). */
const APP_LINK_ORIGIN = "https://app.share.test";

/** The live Entry page's HTML for one Entry of `TOKEN`'s List. */
async function entryPageHtml(
  deps: ShareLinkDeps,
  entryId: string,
): Promise<string> {
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}/${entryId}`),
    deps,
  );
  assertEquals(response.status, 200);
  return await response.text();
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
  // An Entry the List doesn't hold -- another List's, a deleted one's -- is as dead as a revoked
  // link, and so is any Entry under a dead link.
  const otherEntry = await handleShareLinkRequest(
    request(`/share/${TOKEN}/${crypto.randomUUID()}`),
    deps,
  );
  const entryOfDeadLink = await handleShareLinkRequest(
    request(`/share/${DEAD_TOKEN}/${crypto.randomUUID()}`),
    deps,
  );

  const bodies = [];
  for (
    const response of [
      revoked,
      malformed,
      extraSegment,
      unknownPath,
      root,
      otherEntry,
      entryOfDeadLink,
    ]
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
  assertEquals(deps.opened, [DEAD_TOKEN, TOKEN, DEAD_TOKEN]);
});

Deno.test("the pages are never cached, never indexed and run no script, dead or alive", async () => {
  const live = entry({ name: "Burgermeister" });
  const deps = fakeDeps({ [TOKEN]: sharedList({ entries: [live] }) });
  for (
    const path of [
      `/share/${TOKEN}`,
      `/share/${TOKEN}/${live.id}`,
      `/share/${DEAD_TOKEN}`,
    ]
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

Deno.test("the List page lists each Entry as the app does: Name and Rating, linking to its page", async () => {
  const route66 = entry({ name: "Route 66 Steakhouse", rating: 8 });
  const burgermeister = entry({ name: "Burgermeister", rating: 0 });
  const curry = entry({ name: "Curry 36", rating: null });
  const notes = field({ name: "Notes", type: "text" });
  route66.values = [{
    field_id: notes.id,
    type: "text",
    field_option_id: null,
    text_value: "Ask for the secret sauce",
    number_value: null,
    date_value: null,
    boolean_value: null,
  }];
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: true,
        rating_required: false,
        places_enabled: false,
        places_required: false,
        fields: [notes],
      },
      entries: [route66, burgermeister, curry],
    }),
  });
  const html = await pageHtml(deps);
  const text = textOf(html);

  assertStringIncludes(
    text,
    "Route 66 Steakhouse 8.0 Burgermeister 0.0 Curry 36 Unrated",
  );
  for (const e of [route66, burgermeister, curry]) {
    assertStringIncludes(html, `href="/share/${TOKEN}/${e.id}"`);
  }
  // Field values are the Entry page's; the List page stays a list.
  assert(!text.includes("Ask for the secret sauce"));
});

/** The Entry rows of a List page, in order, each as its Name and whether it carries the mark. */
function favoriteMarks(html: string): [string, boolean][] {
  return [...html.matchAll(/<a class="entry-row"[^>]*>([\s\S]*?)<\/a>/g)].map((
    row,
  ) => [
    textOf(/<span class="entry-name">([\s\S]*?)<\/span>/.exec(row[1])![1]),
    row[1].includes('class="favorite"'),
  ]);
}

Deno.test("the List page marks its Favorites, and only them, in the order it always had", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      entries: [
        entry({ name: "Route 66 Steakhouse", rating: 9.8 }),
        entry({ name: "Burgermeister", rating: 6, favorite: true }),
        entry({ name: "Curry 36", favorite: true }),
      ],
    }),
  });
  const html = await pageHtml(deps);

  assertEquals(favoriteMarks(html), [
    ["Route 66 Steakhouse", false],
    ["Burgermeister", true],
    ["Curry 36", true],
  ]);
  assertStringIncludes(html, 'aria-label="Favorite"');
});

Deno.test("an Entry's page marks a Favorite beside its Name, and nothing else", async () => {
  const favorite = entry({ name: "Burgermeister", favorite: true });
  const plain = entry({ name: "Curry 36" });
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [favorite, plain] }),
  });

  const favoriteHtml = await entryPageHtml(deps, favorite.id);
  const plainHtml = await entryPageHtml(deps, plain.id);

  assert(/<h1>Burgermeister<\/h1><span class="favorite"/.test(favoriteHtml));
  assert(!plainHtml.includes('class="favorite"'));
});

Deno.test("an Entry's page shows its Rating and every Field, in Schema order", async () => {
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
  const hours = field({ name: "Opening hours", type: "text", position: 6 });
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
        places_enabled: false,
        places_required: false,
        fields: [cuisine, extras, price, visited, vegan, notes, hours],
      },
      entries: [
        entry({
          id: ROUTE_66_ID,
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
        entry({ id: CURRY_ID, name: "Curry 36", rating: null }),
      ],
    }),
  });
  const html = await entryPageHtml(deps, ROUTE_66_ID);
  const text = textOf(html);

  assertStringIncludes(
    text,
    "Route 66 Steakhouse 8.0 Cuisine Fusion Extras Fries, Shake Price 12.5 " +
      "Visited 1 Mar 2026 Vegan options No Notes Ask for the <secret> sauce " +
      // A Field the Entry holds nothing for shows as empty, as in the app.
      "Opening hours —",
  );
  // User text is escaped, never markup.
  assert(!html.includes("<secret>"));
  // The way back is to the List, never off the Share Link.
  assertStringIncludes(html, `href="/share/${TOKEN}"`);
  assertStringIncludes(text, "Burgers of Berlin");

  // Unrated is its own state, not zero.
  assertStringIncludes(
    textOf(await entryPageHtml(deps, CURRY_ID)),
    "Curry 36 Unrated",
  );
});

Deno.test("a List that has turned Ratings off shows none, though its Entries still hold them", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: false,
        rating_required: false,
        places_enabled: false,
        places_required: false,
        fields: [],
      },
      entries: [
        entry({ id: ROUTE_66_ID, name: "Route 66 Steakhouse", rating: 7.5 }),
      ],
    }),
  });
  for (
    const text of [
      textOf(await pageHtml(deps)),
      textOf(await entryPageHtml(deps, ROUTE_66_ID)),
    ]
  ) {
    assertStringIncludes(text, "Route 66 Steakhouse");
    assert(!text.includes("7.5"));
    assert(!text.includes("Unrated"));
  }
});

/** A List that uses Places, with one Entry, Route 66, at `place`. */
function placesList(
  place: SharedListPlace | null,
  { placesEnabled = true } = {},
): SharedList {
  return sharedList({
    schema: {
      rating_enabled: true,
      rating_required: false,
      places_enabled: placesEnabled,
      places_required: false,
      fields: [field({ name: "Notes", position: 0 })],
    },
    entries: [entry({ id: ROUTE_66_ID, name: "Route 66 Steakhouse", place })],
  });
}

/** The Entry page's Place, if it shows one: what the Place reads as, and the choice it opens --
 * each map app's link, and whether it can be cancelled. */
function placeChooser(html: string): {
  text: string;
  apple: URL;
  google: URL;
  cancellable: boolean;
} | null {
  const place =
    /<button type="button" class="place" popovertarget="([^"]+)">([\s\S]*?)<\/button>/
      .exec(html);
  if (!place) return null;
  const sheet = new RegExp(
    `<div id="${place[1]}"[^>]* popover>([\\s\\S]*?)</div>`,
  )
    .exec(html);
  assert(sheet, "the Place opens a choice of map");
  const links = Object.fromEntries(
    [...sheet[1].matchAll(/<a class="maps-app" href="([^"]*)">([^<]*)<\/a>/g)]
      .map((m) => [m[2], new URL(m[1].replaceAll("&amp;", "&"))]),
  );
  assertEquals(Object.keys(links), ["Apple Maps", "Google Maps"]);
  return {
    text: textOf(place[2]),
    apple: links["Apple Maps"],
    google: links["Google Maps"],
    cancellable: sheet[1].includes(
      `popovertarget="${place[1]}" popovertargetaction="hide">Cancel</button>`,
    ),
  };
}

Deno.test("an Entry's page shows its Place's name and address, opening a choice of Apple or Google Maps", async () => {
  const html = await entryPageHtml(
    fakeDeps({
      [TOKEN]: placesList({
        latitude: 51.505,
        longitude: -0.0911,
        name: "Padella & <Co>",
        address: "6 Southwark St, London SE1 1TQ",
      }),
    }),
    ROUTE_66_ID,
  );
  const place = placeChooser(html);
  assert(place, "the Place opens a choice of map");
  assertEquals(place.text, "Padella & <Co> 6 Southwark St, London SE1 1TQ");
  assertEquals(place.apple.origin, "https://maps.apple.com");
  assertEquals(place.apple.searchParams.get("ll"), "51.505,-0.0911");
  assertEquals(place.apple.searchParams.get("q"), "Padella & <Co>");
  // Pinned at its exact point: a search by name could land on another branch.
  assertEquals(
    place.google.href.split("?")[0],
    "https://www.google.com/maps/search/",
  );
  assertEquals(place.google.searchParams.get("api"), "1");
  assertEquals(place.google.searchParams.get("query"), "51.505,-0.0911");
  // Leaving the page is a choice the visitor can back out of.
  assert(place.cancellable);
  // Opened with HTML alone: the page still runs no script.
  assert(!html.includes("<script"));
  // A name is user text like any other, escaped and never markup.
  assert(!html.includes("<Co>"));
  // Labelled like a Field, after every Field, as the app shows its map below them.
  assertStringIncludes(textOf(html), "Notes — Place Padella & <Co>");
  // A link, not an embedded map: the page still loads nothing from anywhere new.
  assert(!html.includes("<iframe"));
});

Deno.test("a Place with an address but no name shows the address alone", async () => {
  const html = await entryPageHtml(
    fakeDeps({
      [TOKEN]: placesList({
        latitude: 52.52,
        longitude: 13.405,
        name: null,
        address: "Alexanderplatz, 10178 Berlin",
      }),
    }),
    ROUTE_66_ID,
  );
  const place = placeChooser(html);
  assert(place);
  assertEquals(place.text, "Alexanderplatz, 10178 Berlin");
  assertEquals(
    place.apple.searchParams.get("q"),
    "Alexanderplatz, 10178 Berlin",
  );
});

Deno.test("a Place with neither name nor address is a Dropped spot, with its coordinates", async () => {
  const html = await entryPageHtml(
    fakeDeps({
      [TOKEN]: placesList({
        latitude: 46.557712,
        longitude: 8.561234,
        name: null,
        address: null,
      }),
    }),
    ROUTE_66_ID,
  );
  const place = placeChooser(html);
  assert(place);
  assertEquals(place.text, "Dropped spot 46.55771, 8.56123");
  assertEquals(place.apple.searchParams.get("ll"), "46.557712,8.561234");
  assertEquals(place.apple.searchParams.get("q"), "Dropped spot");
  assertEquals(place.google.searchParams.get("query"), "46.557712,8.561234");
});

Deno.test("an Entry with no Place, in a List that uses them, shows no Place row, as the app does", async () => {
  const html = await entryPageHtml(
    fakeDeps({ [TOKEN]: placesList(null) }),
    ROUTE_66_ID,
  );
  assertEquals(placeChooser(html), null);
  assert(!textOf(html).includes("Place"));
});

Deno.test("a List that has turned Places off shows none, though its Entries still hold them", async () => {
  const deps = fakeDeps({
    [TOKEN]: placesList(
      { latitude: 51.505, longitude: -0.0911, name: "Padella", address: null },
      { placesEnabled: false },
    ),
  });
  for (
    const html of [
      await pageHtml(deps),
      await entryPageHtml(deps, ROUTE_66_ID),
    ]
  ) {
    assertStringIncludes(textOf(html), "Route 66 Steakhouse");
    assert(!textOf(html).includes("Padella"));
    assert(!textOf(html).includes("Place"));
    assertEquals(placeChooser(html), null);
  }
});

Deno.test("the List page leaves Places to each Entry's page", async () => {
  const html = await pageHtml(fakeDeps({
    [TOKEN]: placesList({
      latitude: 51.505,
      longitude: -0.0911,
      name: "Padella",
      address: null,
    }),
  }));
  assertStringIncludes(textOf(html), "Route 66 Steakhouse");
  assert(!textOf(html).includes("Padella"));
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

Deno.test("Watching means the app: a Watch link and an App Store banner that opens the List, never a web sign-up", async () => {
  const deps = fakeDeps();
  const html = await pageHtml(deps);
  assertStringIncludes(html, `href="/watch/${TOKEN}"`);
  assertStringIncludes(textOf(html), "Watch in the Curatr app");
  assertStringIncludes(
    html,
    `<meta name="apple-itunes-app" content="app-id=6700000000, app-argument=https://share.test/share/${TOKEN}">`,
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

Deno.test("with an app subdomain, the Watch link and the banner point there, so iOS opens the app, the banner naming the List, not Watch", async () => {
  const deps = fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN });
  const html = await pageHtml(deps);
  assertStringIncludes(html, `href="${APP_LINK_ORIGIN}/watch/${TOKEN}"`);
  assertStringIncludes(
    html,
    `<meta name="apple-itunes-app" content="app-id=6700000000, app-argument=${APP_LINK_ORIGIN}/share/${TOKEN}">`,
  );
});

Deno.test("the app subdomain's Watch link the app didn't take still goes to the App Store", async () => {
  const deps = fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN });
  const response = await handleShareLinkRequest(
    request(`/watch/${TOKEN}`, "GET", APP_LINK_ORIGIN),
    deps,
  );
  assertEquals(response.status, 302);
  assertEquals(
    response.headers.get("location"),
    "https://apps.apple.com/app/id6700000000",
  );

  const unlisted = await handleShareLinkRequest(
    request(`/watch/${TOKEN}`, "GET", APP_LINK_ORIGIN),
    fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN, appStoreId: null }),
  );
  assertEquals(unlisted.status, 200);
  assertStringIncludes(
    textOf(await unlisted.text()),
    "isn't on the App Store yet",
  );
});

Deno.test("the app subdomain claims its own Share and Watch links for the app", async () => {
  const response = await handleShareLinkRequest(
    request("/.well-known/apple-app-site-association", "GET", APP_LINK_ORIGIN),
    fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN }),
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    applinks: {
      details: [{
        appIDs: ["7Z98QB2JNZ.io.curatr.Curatr"],
        components: [{ "/": "/share/*" }, { "/": "/watch/*" }],
      }],
    },
  });
});

Deno.test("the app subdomain serves only Watch links: no List, Profile or Report page", async () => {
  const deps = fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN });
  for (
    const path of [
      `/share/${TOKEN}`,
      "/@kaisu",
      `/report/${TOKEN}`,
      "/copyright",
    ]
  ) {
    const response = await handleShareLinkRequest(
      request(path, "GET", APP_LINK_ORIGIN),
      deps,
    );
    assertEquals(response.status, 404, path);
    await response.body?.cancel();
  }
  assertEquals(deps.opened, []);
  assertEquals(deps.loadedProfiles, []);
});

Deno.test("the page's own domain still serves Watch links once an app subdomain exists", async () => {
  const deps = fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN });
  const response = await handleShareLinkRequest(
    request(`/watch/${TOKEN}`),
    deps,
  );
  assertEquals(response.status, 302);
});

Deno.test("a link preview names the List but never shows a Photo", async () => {
  const main = photo(null, 0);
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      entries: [entry({ id: ROUTE_66_ID, photos: [main] })],
    }),
  });
  for (
    const html of [
      await pageHtml(deps),
      await entryPageHtml(deps, ROUTE_66_ID),
    ]
  ) {
    const head = html.slice(0, html.indexOf("</head>"));
    assertStringIncludes(
      head,
      `<meta property="og:title" content="Burgers of Berlin">`,
    );
    assert(!/og:image|twitter:image/.test(html));
    // The Photo is on the page, but nothing an unfurl reads carries it.
    assertStringIncludes(html, escapeHtml(signedUrl(main.id)));
    assert(!head.includes(main.id));
  }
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

Deno.test("an Entry's page labels each Photo Field, with a tile per Photo it holds", async () => {
  const gallery = field({ name: "Gallery", type: "photo", position: 0 });
  const plates = field({ name: "Plates", type: "photo", position: 1 });
  const unnamed = field({ name: "  ", type: "text", position: 2 });
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: false,
        rating_required: false,
        places_enabled: false,
        places_required: false,
        fields: [gallery, plates, unnamed],
      },
      entries: [entry({
        id: ROUTE_66_ID,
        name: "Route 66 Steakhouse",
        photos: [photo(null, 0), photo(gallery.id, 0), photo(gallery.id, 1)],
      })],
    }),
  });
  const html = await entryPageHtml(deps, ROUTE_66_ID);
  const text = textOf(html);

  assertStringIncludes(text, "Gallery Plates — Field #3 —");
  const galleryValue = html.slice(
    html.indexOf("Gallery"),
    html.indexOf("Plates"),
  );
  assertEquals(galleryValue.match(/class="tile /g)?.length, 2);
});

Deno.test("an Entry past the List page's 200 still has its page", async () => {
  const entries = Array.from(
    { length: 201 },
    (_, i) => entry({ name: `Entry number ${i + 1}` }),
  );
  const deps = fakeDeps({ [TOKEN]: sharedList({ entries }) });
  assertStringIncludes(
    textOf(await entryPageHtml(deps, entries[200].id)),
    "Entry number 201",
  );
});

/** The `src` of every `<img>` in `html`, in page order, unescaped. */
function imageSources(html: string): string[] {
  return [...html.matchAll(/<img [^>]*src="([^"]*)"/g)].map((match) =>
    match[1].replaceAll("&amp;", "&")
  );
}

Deno.test("the List page shows each Entry's Main Photo, signing only the ones it shows", async () => {
  const gallery = field({ name: "Gallery", type: "photo" });
  const route66Main = photo(null, 0);
  const curryMain = photo(null, 0);
  const entries = [
    entry({ name: "Route 66", photos: [route66Main, photo(gallery.id, 0)] }),
    entry({ name: "No photo" }),
    entry({ name: "Curry 36", photos: [curryMain] }),
    ...Array.from({ length: 198 }, () => entry({})),
    entry({ name: "Past the 200", photos: [photo(null, 0)] }),
  ];
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: true,
        rating_required: false,
        places_enabled: false,
        places_required: false,
        fields: [gallery],
      },
      entries,
    }),
  });
  const html = await pageHtml(deps);

  assertEquals(deps.signed, [[route66Main.id, curryMain.id]]);
  // On the strength of the link it was opened with, so a regenerated one signs nothing (#111).
  assertEquals(deps.signedWith, [TOKEN]);
  assertEquals(imageSources(html), [
    signedUrl(route66Main.id),
    signedUrl(curryMain.id),
  ]);
  // The Entry without one keeps the app's empty tile.
  const noPhotoRow = html.slice(
    html.lastIndexOf("<li>", html.indexOf("No photo")),
    html.indexOf("</li>", html.indexOf("No photo")),
  );
  assertStringIncludes(noPhotoRow, "<svg");
  assert(!noPhotoRow.includes("<img"));
});

Deno.test("an Entry's page shows its Main Photo and each Photo Field's Photos, in order", async () => {
  const gallery = field({ name: "Gallery", type: "photo", position: 0 });
  const main = photo(null, 0);
  const first = photo(gallery.id, 0);
  const second = photo(gallery.id, 1);
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      schema: {
        rating_enabled: true,
        rating_required: false,
        places_enabled: false,
        places_required: false,
        fields: [gallery],
      },
      entries: [
        entry({ id: ROUTE_66_ID, photos: [main, first, second] }),
        entry({ id: CURRY_ID, photos: [photo(null, 0)] }),
      ],
    }),
  });
  const html = await entryPageHtml(deps, ROUTE_66_ID);

  // Only this Entry's Photos are asked for -- never another Entry's.
  assertEquals(deps.signed, [[main.id, first.id, second.id]]);
  assertEquals(deps.signedWith, [TOKEN]);
  assertEquals(imageSources(html), [
    signedUrl(main.id),
    signedUrl(first.id),
    signedUrl(second.id),
  ]);
  const galleryValue = html.slice(html.indexOf("Gallery"));
  assertEquals(imageSources(galleryValue).length, 2);
});

Deno.test("a Photo the signer won't sign -- deleted since, say -- shows as the empty tile", async () => {
  const main = photo(null, 0);
  const deps = fakeDeps(
    {
      [TOKEN]: sharedList({
        entries: [entry({ id: ROUTE_66_ID, photos: [main] })],
      }),
    },
    { signPhotoUrls: async () => ({}) },
  );
  for (
    const html of [
      await pageHtml(deps),
      await entryPageHtml(deps, ROUTE_66_ID),
    ]
  ) {
    assertEquals(imageSources(html), []);
    assertStringIncludes(html, "<svg");
  }
});

Deno.test("a page with no Photos to show asks for none", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }),
  });
  await pageHtml(deps);
  await entryPageHtml(deps, ROUTE_66_ID);
  assertEquals(deps.signed, []);
});

Deno.test("a dead link signs no Photo", async () => {
  const deps = fakeDeps();
  for (
    const path of [
      `/share/${DEAD_TOKEN}`,
      `/share/${DEAD_TOKEN}/${ROUTE_66_ID}`,
    ]
  ) {
    const response = await handleShareLinkRequest(request(path), deps);
    assertEquals(response.status, 404);
  }
  assertEquals(deps.signed, []);
});

Deno.test("Photos that fail to sign leave the page up, with empty tiles", async () => {
  const deps = fakeDeps(
    {
      [TOKEN]: sharedList({
        entries: [entry({ name: "Route 66", photos: [photo(null, 0)] })],
      }),
    },
    {
      signPhotoUrls: async () => {
        throw new Error("storage down");
      },
    },
  );
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    deps,
  );
  assertEquals(response.status, 200);
  const html = await response.text();
  assertStringIncludes(textOf(html), "Route 66");
  assertEquals(imageSources(html), []);
});

Deno.test("the pages load images from the Supabase project only", async () => {
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    fakeDeps(),
  );
  assertStringIncludes(
    response.headers.get("content-security-policy") ?? "",
    `img-src ${PHOTO_ORIGIN};`,
  );
});

// ---------------------------------------------------------------------------------------------
// Profiles (#91)

/** The live Profile page's HTML at `path`. */
async function profileHtml(
  deps: ShareLinkDeps,
  path = "/@kaisu",
): Promise<string> {
  const response = await handleShareLinkRequest(request(path), deps);
  assertEquals(response.status, 200);
  return await response.text();
}

const OTHER_TOKEN = "Zz9yXx8wVv7uTt6sRr5qPp4oNn3mLl2k";

Deno.test("/@handle shows the Account's name, Handle and Public Lists, each opening its Share Link", async () => {
  const deps = fakeDeps(undefined, {}, {
    kaisu: profile({
      lists: [
        profileList({
          details: {
            name: "Burgers of Berlin",
            description: "Best first",
            icon: null,
          },
        }),
        profileList({
          share_token: OTHER_TOKEN,
          details: { name: "Books 2026", description: null, icon: null },
        }),
      ],
    }),
  });
  const response = await handleShareLinkRequest(request("/@kaisu"), deps);
  assertEquals(response.status, 200);
  assertEquals(response.headers.get("cache-control"), "no-store");
  assertEquals(response.headers.get("x-robots-tag"), "noindex, nofollow");
  const html = await response.text();
  const text = textOf(html);
  assertStringIncludes(text, "Kai Su @kaisu");
  assert(text.indexOf("Burgers of Berlin") < text.indexOf("Books 2026"));
  assertStringIncludes(text, "Best first");
  assertStringIncludes(html, `href="/share/${TOKEN}"`);
  assertStringIncludes(html, `href="/share/${OTHER_TOKEN}"`);
  assert(!/<script/i.test(html));
  assertEquals(deps.loadedProfiles, ["kaisu"]);
});

Deno.test("a Profile with no display name goes by its Handle", async () => {
  const deps = fakeDeps(undefined, {}, {
    user_ab12cd34ef: profile({ handle: "user_ab12cd34ef", display_name: null }),
  });
  const html = await profileHtml(deps, "/@user_ab12cd34ef");
  assertStringIncludes(html, "<h1>@user_ab12cd34ef</h1>");
  assertStringIncludes(html, `<title>@user_ab12cd34ef</title>`);
});

Deno.test("a Profile with no Public Lists says so", async () => {
  const html = await profileHtml(fakeDeps());
  assertStringIncludes(textOf(html), "No Public Lists yet.");
});

Deno.test("a List the Account can edit but doesn't own says whose it is", async () => {
  const deps = fakeDeps(undefined, {}, {
    kaisu: profile({
      lists: [
        profileList({ owner: { handle: "mia", display_name: "Mia Meta" } }),
      ],
    }),
  });
  assertStringIncludes(
    textOf(await profileHtml(deps)),
    "Burgers of Berlin with @mia",
  );
});

/** A Profile page showing one List with this icon. */
async function profileHtmlWithIcon(icon: unknown): Promise<string> {
  return await profileHtml(fakeDeps(undefined, {}, {
    kaisu: profile({
      lists: [profileList({
        details: { name: "Burgers of Berlin", description: null, icon },
      })],
    }),
  }));
}

Deno.test("a List's card takes its colour and the ink that reads on it, as the app's card does", async () => {
  for (
    const [stored, style] of [
      ["#FF7A70", "background:#ff7a70;color:#000000"],
      ["#B79CFF", "background:#b79cff;color:#000000"],
      ["#000000", "background:#000000;color:#ffffff"],
      ["#FFFFFF", "background:#ffffff;color:#000000"],
      // A hex from when any could be typed keeps its colour.
      ["#3A1F5D", "background:#3a1f5d;color:#ffffff"],
      ["#DFF5E1", "background:#dff5e1;color:#000000"],
    ]
  ) {
    assertStringIncludes(
      await profileHtmlWithIcon({ kind: "none", background_color: stored }),
      `style="${style}"`,
    );
  }
});

Deno.test("a List's card softens its supporting text only where that reads", async () => {
  assertStringIncludes(
    await profileHtmlWithIcon({ kind: "none", background_color: "#777777" }),
    `style="background:#777777;color:#000000;--line-opacity:1"`,
  );
  assertStringIncludes(
    await profileHtmlWithIcon({ kind: "none", background_color: "#FF7A70" }),
    `style="background:#ff7a70;color:#000000"`,
  );
});

Deno.test("a stored font colour isn't drawn", async () => {
  assertStringIncludes(
    await profileHtmlWithIcon({
      kind: "symbol",
      name: "fork.knife",
      icon_color: "#F2E8CF",
      background_color: "#5FD9D0",
    }),
    `style="background:#5fd9d0;color:#000000"`,
  );
});

Deno.test("an old preset draws as the nearest new one, by name or hex", async () => {
  for (
    const [name, hex, drawn] of [
      ["red", "#CC5C5C", "#ff7a70"],
      ["orange", "#CCB05C", "#ffdc58"],
      ["yellow", "#94CC5C", "#7edc8b"],
      ["green", "#5CCC78", "#7edc8b"],
      ["teal", "#5CCCCC", "#5fd9d0"],
      ["blue", "#5C78CC", "#74b9ff"],
      ["purple", "#945CCC", "#b79cff"],
      ["pink", "#CC5CB0", "#ff90e8"],
      ["white", "#FFFFFF", "#ffffff"],
      ["black", "#000000", "#000000"],
    ]
  ) {
    for (const stored of [name, hex, hex.toLowerCase()]) {
      assertStringIncludes(
        await profileHtmlWithIcon({ kind: "none", background_color: stored }),
        `style="background:${drawn};`,
      );
    }
  }
});

Deno.test("a List with no readable colour keeps the page's own card", async () => {
  for (const stored of [undefined, "hologram", "#FFF", "toString"]) {
    const html = await profileHtmlWithIcon({
      kind: "symbol",
      name: "fork.knife",
      background_color: stored,
    });
    assertEquals(html.includes('style="background:'), false);
  }
});

Deno.test("a List with a photo icon shows it, signing only the Lists' icons", async () => {
  const iconId = crypto.randomUUID();
  const deps = fakeDeps(undefined, {}, {
    kaisu: profile({
      lists: [
        profileList({
          details: {
            name: "A",
            description: null,
            icon: { kind: "photo", photo_id: iconId },
          },
        }),
        profileList({ details: { name: "B", description: null, icon: null } }),
      ],
    }),
  });
  const html = await profileHtml(deps);
  assertStringIncludes(html, escapeHtml(signedUrl(iconId)));
  assertEquals(deps.signed, [[iconId]]);
  // A Profile is public: no Share Link token stands behind its Photos.
  assertEquals(deps.signedWith, [null]);
});

Deno.test("a Handle nobody holds, or no Handle at all, is the same 404 as a dead Share Link", async () => {
  const deps = fakeDeps();
  const deadLink =
    await (await handleShareLinkRequest(request(`/share/${DEAD_TOKEN}`), deps))
      .text();
  for (
    const path of [
      "/@nobody",
      "/@ab",
      "/@kai%20su",
      "/@kaisu/lists",
      "/@",
      "/@toolonghandle_abcdefghij",
    ]
  ) {
    const response = await handleShareLinkRequest(request(path), deps);
    assertEquals(response.status, 404, path);
    assertEquals(await response.text(), deadLink, path);
  }
  // Only a well-formed Handle is ever looked up.
  assertEquals(deps.loadedProfiles, ["nobody"]);
});

Deno.test("a Handle's address works whatever its case", async () => {
  const html = await profileHtml(fakeDeps(), "/@KaiSu");
  assertStringIncludes(textOf(html), "@kaisu");
});

Deno.test("a failed Profile lookup is a server error, never mistaken for a dead link", async () => {
  const deps = fakeDeps(undefined, {
    loadProfile: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleShareLinkRequest(request("/@kaisu"), deps);
  assertEquals(response.status, 500);
  assert(!(await response.text()).includes("db down"));
});

Deno.test("a shared List names its owner, linking to their Profile", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      owner: { handle: "kaisu", display_name: "Kai Su" },
      entries: [entry({ id: ROUTE_66_ID })],
    }),
  });
  const html = await pageHtml(deps);
  assertStringIncludes(html, `<a href="/@kaisu">Kai Su</a>`);
  assertStringIncludes(textOf(html), "by Kai Su");

  const noName = fakeDeps({
    [TOKEN]: sharedList({
      owner: { handle: "user_ab12cd34ef", display_name: null },
    }),
  });
  assertStringIncludes(
    await pageHtml(noName),
    `<a href="/@user_ab12cd34ef">@user_ab12cd34ef</a>`,
  );

  const ownerless = await pageHtml(fakeDeps());
  assert(!textOf(ownerless).includes("by "));
});

Deno.test("a Profile shows its picture and bio above its Lists", async () => {
  const pictureId = crypto.randomUUID();
  const deps = fakeDeps(undefined, {}, {
    kaisu: profile({
      bio: "Eating my way through Berlin,\none burger at a time.",
      picture_photo_id: pictureId,
      lists: [profileList()],
    }),
  });
  const html = await profileHtml(deps);
  const text = textOf(html);
  assertStringIncludes(
    text,
    "Kai Su @kaisu Eating my way through Berlin, one burger at a time. Burgers of Berlin",
  );
  assertStringIncludes(html, `class="picture"`);
  assertStringIncludes(html, escapeHtml(signedUrl(pictureId)));
  assertEquals(deps.signed, [[pictureId]]);
  assertEquals(deps.signedWith, [null]);
});

Deno.test("a Profile with no picture shows the default profile icon, and no bio shows nothing", async () => {
  const html = await profileHtml(fakeDeps());
  assertStringIncludes(html, `class="picture default"`);
  assert(!html.includes(`class="bio"`));
});

Deno.test("a picture that won't sign shows the default icon", async () => {
  const deps = fakeDeps(undefined, {
    signPhotoUrls: async () => ({}),
  }, { kaisu: profile({ picture_photo_id: crypto.randomUUID() }) });
  assertStringIncludes(await profileHtml(deps), `class="picture default"`);
});

// -----------------------------------------------------------------------------------------------
// Reports (#93)

function postForm(
  path: string,
  fields: Record<string, string>,
  ip: string | null = VISITOR_IP,
): Request {
  const headers: Record<string, string> = {
    "content-type": "application/x-www-form-urlencoded",
  };
  if (ip !== null) headers["cf-connecting-ip"] = ip;
  return new Request(`https://share.test${path}`, {
    method: "POST",
    headers,
    body: new URLSearchParams(fields).toString(),
  });
}

/** The form token in a Report form's HTML. */
function formTokenIn(html: string): string {
  const token = /<input type="hidden" name="form_token" value="([^"]*)">/
    .exec(html)?.[1];
  assert(token !== undefined, "the form carries a form token");
  return token;
}

/** The token on the Report form at `path`, as `ip` fetched it. */
async function fetchFormToken(
  deps: ShareLinkDeps,
  path: string,
  ip: string = VISITOR_IP,
): Promise<string> {
  const response = await handleShareLinkRequest(
    request(path, "GET", undefined, ip),
    deps,
  );
  assertEquals(response.status, 200, path);
  return formTokenIn(await response.text());
}

/** Sends a Report as a visitor does: fetching its form, then posting it back with its token. */
async function sendReport(
  deps: ShareLinkDeps,
  path: string,
  fields: Record<string, string>,
  ip: string = VISITOR_IP,
): Promise<Response> {
  const formToken = await fetchFormToken(deps, path, ip);
  return await handleShareLinkRequest(
    postForm(path, { ...fields, form_token: formToken }, ip),
    deps,
  );
}

/** A confirmation path for a Report that was never recorded: a fresh id, under `root`. */
function assertDroppedConfirmation(response: Response, root: string): void {
  assertEquals(response.status, 303);
  const location = response.headers.get("location") ?? "";
  const match = new RegExp(`^${root}/received/([0-9a-f-]{36})$`).exec(
    location,
  );
  assert(match !== null, location);
  assert(match[1] !== REPORT_ID, "never the id of a Report that was recorded");
}

Deno.test("the List page and each Entry's page link to reporting it, and give the contact address", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }),
  });
  const listHtml = await pageHtml(deps);
  assertStringIncludes(listHtml, `href="/report/${TOKEN}"`);
  assertStringIncludes(listHtml, "support@getcuratr.app");

  const entryHtml = await entryPageHtml(deps, ROUTE_66_ID);
  assertStringIncludes(entryHtml, `href="/report/${TOKEN}/${ROUTE_66_ID}"`);
  assertStringIncludes(entryHtml, "support@getcuratr.app");
});

Deno.test("a Report form asks for a category and an account of the problem, and routes copyright away", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({
      entries: [entry({ id: ROUTE_66_ID, name: "Route 66 Steakhouse" })],
    }),
  });
  const listForm = await handleShareLinkRequest(
    request(`/report/${TOKEN}`),
    deps,
  );
  assertEquals(listForm.status, 200);
  const listHtml = await listForm.text();
  assertStringIncludes(textOf(listHtml), "Report Burgers of Berlin");
  assertStringIncludes(
    listHtml,
    `<form method="post" action="/report/${TOKEN}">`,
  );
  for (
    const category of [
      "sexual_content",
      "violence_or_hate",
      "harassment",
      "illegal",
      "other",
    ]
  ) {
    assertStringIncludes(listHtml, `value="${category}"`);
  }
  assertStringIncludes(listHtml, `<textarea name="details"`);
  // Copyright isn't a category: a valid claim needs what this form doesn't collect.
  assert(!listHtml.includes(`value="copyright"`));
  assertStringIncludes(listHtml, `href="/copyright"`);

  const entryForm = await handleShareLinkRequest(
    request(`/report/${TOKEN}/${ROUTE_66_ID}`),
    deps,
  );
  assertEquals(entryForm.status, 200);
  const entryHtml = await entryForm.text();
  assertStringIncludes(textOf(entryHtml), "Report Route 66 Steakhouse");
  assertStringIncludes(
    entryHtml,
    `<form method="post" action="/report/${TOKEN}/${ROUTE_66_ID}">`,
  );
});

Deno.test("a Report form for a dead link, or an Entry its List doesn't hold, is the one 404", async () => {
  const deps = fakeDeps();
  const notFound = await (await handleShareLinkRequest(
    request(`/share/${DEAD_TOKEN}`),
    deps,
  )).text();
  for (
    const path of [
      `/report/${DEAD_TOKEN}`,
      `/report/${TOKEN}/${crypto.randomUUID()}`,
      `/report/not-a-token`,
    ]
  ) {
    const response = await handleShareLinkRequest(request(path), deps);
    assertEquals(response.status, 404, path);
    assertEquals(await response.text(), notFound, path);
  }
});

Deno.test("submitting a Report records it and leads to a page confirming its receipt", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }),
  });
  const response = await sendReport(deps, `/report/${TOKEN}/${ROUTE_66_ID}`, {
    category: "harassment",
    details: "  Names my neighbour and insults her.  ",
  });
  assertEquals(response.status, 303);
  assertEquals(
    response.headers.get("location"),
    `/report/${TOKEN}/received/${REPORT_ID}`,
  );
  assertEquals(deps.reports, [{
    token: TOKEN,
    entryId: ROUTE_66_ID,
    category: "harassment",
    details: "Names my neighbour and insults her.",
    reporterIp: VISITOR_IP,
  }]);

  const listReport = await sendReport(deps, `/report/${TOKEN}`, {
    category: "other",
    details: "Spam.",
  });
  assertEquals(listReport.status, 303);
  assertEquals(deps.reports[1].entryId, null);

  const confirmation = await handleShareLinkRequest(
    request(`/report/${TOKEN}/received/${REPORT_ID}`),
    deps,
  );
  assertEquals(confirmation.status, 200);
  const html = await confirmation.text();
  const text = textOf(html);
  assertStringIncludes(text, "We've received your report");
  // DSA Article 16: the email field says what it's for.
  assertStringIncludes(text, "so we can tell you what we decided");
  assertStringIncludes(
    html,
    `<form method="post" action="/report/${TOKEN}/received/${REPORT_ID}">`,
  );
  assertStringIncludes(html, `type="email" name="email"`);
  assertStringIncludes(html, `href="/share/${TOKEN}"`);
});

Deno.test("a Report missing its account of the problem, or with no real category, is sent back to fix", async () => {
  const deps = fakeDeps();
  for (
    const fields of [
      { category: "harassment", details: "   " } as Record<string, string>,
      { category: "copyright", details: "This is my photo." },
      { details: "No category." },
    ]
  ) {
    const response = await handleShareLinkRequest(
      postForm(`/report/${TOKEN}`, fields),
      deps,
    );
    assertEquals(response.status, 400, JSON.stringify(fields));
    const html = await response.text();
    assertStringIncludes(
      html,
      `<form method="post" action="/report/${TOKEN}">`,
    );
    assertStringIncludes(html, `class="error"`);
    // Sent back with a token of its own, so fixing it needs no fresh fetch.
    formTokenIn(html);
  }
  assertEquals(deps.reports, []);

  // What was typed comes back, so nothing is lost.
  const kept = await handleShareLinkRequest(
    postForm(`/report/${TOKEN}`, { details: "Typed <this>" }),
    deps,
  );
  assertStringIncludes(await kept.text(), "Typed &lt;this&gt;</textarea>");
});

Deno.test("a Report through a link that's died since its form was fetched is the one 404", async () => {
  const lists = { [TOKEN]: sharedList() };
  const deps = fakeDeps(lists);
  const formToken = await fetchFormToken(deps, `/report/${TOKEN}`);
  delete (lists as Record<string, SharedList>)[TOKEN];
  const response = await handleShareLinkRequest(
    postForm(`/report/${TOKEN}`, {
      category: "other",
      details: "Late.",
      form_token: formToken,
    }),
    deps,
  );
  assertEquals(response.status, 404);
});

Deno.test("a Report that fails to save is a server error, and says so", async () => {
  const deps = fakeDeps(undefined, {
    submitReport: async () => {
      throw new Error("db down");
    },
  });
  const response = await sendReport(deps, `/report/${TOKEN}`, {
    category: "other",
    details: "Spam.",
  });
  assertEquals(response.status, 500);
  assert(!(await response.text()).includes("db down"));
});

Deno.test("each Report form carries a token proving this visitor fetched it", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }),
  });
  for (
    const path of [
      `/report/${TOKEN}`,
      `/report/${TOKEN}/${ROUTE_66_ID}`,
      "/report/@kaisu",
    ]
  ) {
    const token = await fetchFormToken(deps, path);
    assert(token !== "", path);
    assert(
      token !== await fetchFormToken(deps, path, "203.0.113.8"),
      "another visitor's form carries another token",
    );
  }
});

Deno.test("a Report without a good form token is dropped, but the visitor is told it arrived", async () => {
  const deps = fakeDeps({
    [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }),
  });
  const fields = { category: "other", details: "Spam." };
  const listToken = await fetchFormToken(deps, `/report/${TOKEN}`);
  const entryToken = await fetchFormToken(
    deps,
    `/report/${TOKEN}/${ROUTE_66_ID}`,
  );
  const otherVisitorsToken = await fetchFormToken(
    deps,
    `/report/${TOKEN}`,
    "203.0.113.8",
  );
  const cases: [string, Record<string, string>, string | null][] = [
    ["missing", fields, VISITOR_IP],
    ["forged", { ...fields, form_token: "1760961600.forged" }, VISITOR_IP],
    ["another subject's", { ...fields, form_token: entryToken }, VISITOR_IP],
    [
      "another visitor's",
      { ...fields, form_token: otherVisitorsToken },
      VISITOR_IP,
    ],
    ["sent from no known address", { ...fields, form_token: listToken }, null],
  ];
  for (const [label, form, ip] of cases) {
    const response = await handleShareLinkRequest(
      postForm(`/report/${TOKEN}`, form, ip),
      deps,
    );
    assertDroppedConfirmation(response, `/report/${TOKEN}`);
    const confirmation = await handleShareLinkRequest(
      request(response.headers.get("location")!),
      deps,
    );
    assertEquals(confirmation.status, 200, label);
    assertStringIncludes(
      textOf(await confirmation.text()),
      "We've received your report",
    );
  }
  assertEquals(deps.reports, []);
});

Deno.test("a form token over a day old is dropped the same way", async () => {
  let now = NOW;
  const deps = fakeDeps(undefined, { now: () => now });
  const formToken = await fetchFormToken(deps, "/report/@kaisu");
  now = new Date(NOW.getTime() + (FORM_TOKEN_LIFETIME_SECONDS + 1) * 1000);
  const response = await handleShareLinkRequest(
    postForm("/report/@kaisu", {
      category: "other",
      details: "Spam.",
      form_token: formToken,
    }),
    deps,
  );
  assertDroppedConfirmation(response, "/report/@kaisu");
  assertEquals(deps.profileReports, []);
});

Deno.test("a forged form token for a Handle no Account holds is dropped too, never a 404 to probe with", async () => {
  const deps = fakeDeps();
  const response = await handleShareLinkRequest(
    postForm("/report/@nobody", { category: "other", details: "Probing." }),
    deps,
  );
  assertDroppedConfirmation(response, "/report/@nobody");
  assertEquals(deps.profileReports, []);
});

Deno.test("a Report a limit drops is confirmed like any other", async () => {
  const deps = fakeDeps();
  for (const path of [`/report/${TOKEN}`, "/report/@kaisu"]) {
    const response = await sendReport(
      deps,
      path,
      { category: "other", details: "Again." },
      NOISY_IP,
    );
    assertDroppedConfirmation(response, path);
  }
  assertEquals(deps.reports, []);
  assertEquals(deps.profileReports, []);
});

Deno.test("a dead link's Report form is the 404, minting no token", async () => {
  const deps = fakeDeps();
  const response = await handleShareLinkRequest(
    request(`/report/${DEAD_TOKEN}`),
    deps,
  );
  assertEquals(response.status, 404);
  assert(!(await response.text()).includes("form_token"));
});

Deno.test("the reporter can leave an email address on the confirmation", async () => {
  const deps = fakeDeps();
  const path = `/report/${TOKEN}/received/${REPORT_ID}`;

  const invalid = await handleShareLinkRequest(
    postForm(path, { email: "nope" }),
    deps,
  );
  assertEquals(invalid.status, 400);
  assertStringIncludes(await invalid.text(), `class="error"`);

  const added = await handleShareLinkRequest(
    postForm(path, { email: " reporter@example.com " }),
    deps,
  );
  assertEquals(added.status, 200);
  assertStringIncludes(textOf(await added.text()), "reporter@example.com");
  assertEquals(deps.emails, [[REPORT_ID, "reporter@example.com"]]);

  const unknown = await handleShareLinkRequest(
    postForm(`/report/${TOKEN}/received/${crypto.randomUUID()}`, {
      email: "reporter@example.com",
    }),
    deps,
  );
  assertEquals(unknown.status, 404);
});

Deno.test("copyright claims go to the designated agent, not a Report", async () => {
  const response = await handleShareLinkRequest(
    request("/copyright"),
    fakeDeps(),
  );
  assertEquals(response.status, 200);
  const html = await response.text();
  const text = textOf(html);
  assertStringIncludes(text, "Designated Agent");
  assertStringIncludes(text, "support@getcuratr.app");
  assertStringIncludes(text, "512(c)(3)");
  assert(!html.includes("<form"));
});

Deno.test("Report pages may post their forms to this site and nowhere else; other pages still take no POST", async () => {
  const deps = fakeDeps();
  const form = await handleShareLinkRequest(request(`/report/${TOKEN}`), deps);
  const csp = form.headers.get("content-security-policy") ?? "";
  assertStringIncludes(csp, "form-action 'self'");
  assertStringIncludes(csp, "script-src 'none'");
  assertEquals(form.headers.get("cache-control"), "no-store");
  assert(!/<script/i.test(await form.text()));

  for (const path of [`/share/${TOKEN}`, "/@kaisu", "/copyright"]) {
    const post = await handleShareLinkRequest(request(path, "POST"), deps);
    assertEquals(post.status, 405, path);
  }
});

Deno.test("a Profile links to reporting it, and gives the contact address", async () => {
  const response = await handleShareLinkRequest(request("/@kaisu"), fakeDeps());
  const html = await response.text();
  assertStringIncludes(html, `href="/report/@kaisu"`);
  assertStringIncludes(textOf(html), "Report this Profile");
  assertStringIncludes(html, "support@getcuratr.app");
});

Deno.test("a Profile's Report form is about its name, and goes back to the Profile", async () => {
  const response = await handleShareLinkRequest(
    request("/report/@KaiSu"),
    fakeDeps(),
  );
  assertEquals(response.status, 200);
  const html = await response.text();
  const text = textOf(html);
  assertStringIncludes(text, "Report Kai Su");
  assertStringIncludes(text, "this Profile");
  assertStringIncludes(html, `<form method="post" action="/report/@kaisu">`);
  assertStringIncludes(html, `href="/@kaisu"`);
  assertStringIncludes(html, `value="harassment"`);
  assertStringIncludes(html, `href="/copyright"`);
});

Deno.test("submitting a Profile's Report records it by Handle, with no List or Entry", async () => {
  const deps = fakeDeps();
  const response = await sendReport(deps, "/report/@kaisu", {
    category: "harassment",
    details: "  The display name is a slur.  ",
  });
  assertEquals(response.status, 303);
  assertEquals(
    response.headers.get("location"),
    `/report/@kaisu/received/${REPORT_ID}`,
  );
  assertEquals(deps.profileReports, [{
    handle: "kaisu",
    category: "harassment",
    details: "The display name is a slur.",
    reporterIp: VISITOR_IP,
  }]);
  assertEquals(deps.reports, []);

  const confirmation = await handleShareLinkRequest(
    request(`/report/@kaisu/received/${REPORT_ID}`),
    deps,
  );
  assertEquals(confirmation.status, 200);
  const html = await confirmation.text();
  assertStringIncludes(textOf(html), "We've received your report");
  assertStringIncludes(
    html,
    `<form method="post" action="/report/@kaisu/received/${REPORT_ID}">`,
  );
  assertStringIncludes(html, `href="/@kaisu"`);
  assertStringIncludes(textOf(html), "Back to the Profile");

  const added = await handleShareLinkRequest(
    postForm(`/report/@kaisu/received/${REPORT_ID}`, {
      email: "reporter@example.com",
    }),
    deps,
  );
  assertEquals(added.status, 200);
  assertStringIncludes(await added.text(), `href="/@kaisu"`);
  assertEquals(deps.emails, [[REPORT_ID, "reporter@example.com"]]);
});

Deno.test("a Profile's Report missing its account of the problem is sent back to fix", async () => {
  const deps = fakeDeps();
  const response = await handleShareLinkRequest(
    postForm("/report/@kaisu", { category: "other", details: " " }),
    deps,
  );
  assertEquals(response.status, 400);
  const html = await response.text();
  assertStringIncludes(html, `<form method="post" action="/report/@kaisu">`);
  assertStringIncludes(html, `class="error"`);
  assertEquals(deps.profileReports, []);
});

Deno.test("reporting a Handle no Account holds, or one that isn't a Handle, is the one 404", async () => {
  const deps = fakeDeps();
  const notFound = await (await handleShareLinkRequest(
    request(`/share/${DEAD_TOKEN}`),
    deps,
  )).text();
  for (
    const req of [
      request("/report/@nobody"),
      request("/report/@x"),
      request("/report/@kaisu/extra"),
      request(`/report/@kaisu/received/not-a-uuid`),
    ]
  ) {
    const response = await handleShareLinkRequest(req, deps);
    assertEquals(response.status, 404, `${req.method} ${req.url}`);
    assertEquals(await response.text(), notFound, req.url);
  }
  assertEquals(deps.profileReports, []);
});

Deno.test("a Profile's Report that fails to save is a server error, and says so", async () => {
  const deps = fakeDeps(undefined, {
    submitProfileReport: async () => {
      throw new Error("db down");
    },
  });
  const response = await sendReport(deps, "/report/@kaisu", {
    category: "other",
    details: "Spam.",
  });
  assertEquals(response.status, 500);
  assert(!(await response.text()).includes("db down"));
});

Deno.test("the pages set their text in Muli, the app's typeface, served from here", async () => {
  const response = await handleShareLinkRequest(
    request(`/share/${TOKEN}`),
    fakeDeps(),
  );
  // From this domain only: a font host elsewhere would learn every visitor's address.
  assertStringIncludes(
    response.headers.get("content-security-policy") ?? "",
    "font-src 'self'",
  );
  const html = await response.text();
  assertStringIncludes(
    html,
    `src: url("/fonts/muli-400.v1.woff2") format("woff2")`,
  );
  assertStringIncludes(
    html,
    `src: url("/fonts/muli-700.v1.woff2") format("woff2")`,
  );
  assertStringIncludes(html, `font-family: "Muli", -apple-system`);
});

Deno.test("Muli's two weights are served as WOFF2, cached for good", async () => {
  for (const weight of ["400", "700"]) {
    for (const origin of [undefined, APP_LINK_ORIGIN]) {
      const response = await handleShareLinkRequest(
        request(`/fonts/muli-${weight}.v1.woff2`, "GET", origin),
        fakeDeps(undefined, { appLinkOrigin: APP_LINK_ORIGIN }),
      );
      assertEquals(
        response.status,
        200,
        `${weight} on ${origin ?? "the Share Link origin"}`,
      );
      assertEquals(response.headers.get("content-type"), "font/woff2");
      assertEquals(
        response.headers.get("cache-control"),
        "public, max-age=31536000, immutable",
      );
      const bytes = new Uint8Array(await response.arrayBuffer());
      // Every WOFF2 file opens with the signature "wOF2".
      assertEquals(new TextDecoder().decode(bytes.slice(0, 4)), "wOF2");
    }
  }
});

Deno.test("a font this domain doesn't have is the uniform 404", async () => {
  for (
    const path of [
      "/fonts/muli-900.v1.woff2",
      "/fonts/",
      "/fonts/muli-400.woff2",
    ]
  ) {
    const response = await handleShareLinkRequest(request(path), fakeDeps());
    assertEquals(response.status, 404, path);
  }
});

// ---------------------------------------------------------------------------------------------
// Intimate image Reports (#197, #189; OSA s.20A)

const INTIMATE_PATH = `/intimate-image/${TOKEN}/${ROUTE_66_ID}`;

function intimateDeps() {
  return fakeDeps({ [TOKEN]: sharedList({ entries: [entry({ id: ROUTE_66_ID })] }) });
}

const COMPLETE_INTIMATE_REPORT = {
  subject_role: "subject",
  email: " me@example.com ",
  details: "",
  declared: "on",
};

Deno.test("an Entry's Report form points to the intimate image Report; a List's and a Profile's don't", async () => {
  const deps = intimateDeps();
  const entryForm = await (await handleShareLinkRequest(request(`/report/${TOKEN}/${ROUTE_66_ID}`), deps)).text();
  assertStringIncludes(entryForm, `href="${INTIMATE_PATH}"`);
  const listForm = await (await handleShareLinkRequest(request(`/report/${TOKEN}`), deps)).text();
  assert(!listForm.includes("/intimate-image/"));
});

Deno.test("the intimate image form asks who is shown, an address and the declarations, each labelled", async () => {
  const html = await (await handleShareLinkRequest(request(INTIMATE_PATH), intimateDeps())).text();
  assertStringIncludes(html, "<legend>Who is in the image?</legend>");
  assertStringIncludes(html, 'name="subject_role" value="subject"');
  assertStringIncludes(html, 'name="subject_role" value="acting_for_subject"');
  assertStringIncludes(html, '<label class="label" for="email">');
  assertStringIncludes(html, 'id="email" value="" autocomplete="email" aria-describedby="email-hint" required');
  assertStringIncludes(html, 'name="declared"');
  assertStringIncludes(html, "within 48 hours");
});

Deno.test("a complete intimate image Report is sent on with its declarations, and confirmed", async () => {
  const deps = intimateDeps();
  const response = await sendReport(deps, INTIMATE_PATH, COMPLETE_INTIMATE_REPORT);

  assertEquals(response.status, 303);
  assertEquals(response.headers.get("location"), `${INTIMATE_PATH}/received`);
  assertEquals(deps.intimateImageReports, [{
    token: TOKEN,
    entryId: ROUTE_66_ID,
    subjectRole: "subject",
    declared: true,
    email: "me@example.com",
    details: "",
    reporterIp: VISITOR_IP,
  }]);
  const received = await (await handleShareLinkRequest(request(`${INTIMATE_PATH}/received`), deps)).text();
  assertStringIncludes(received, "We've received your report");
});

Deno.test("an intimate image Report missing anything it needs is sent back to fix, with why", async () => {
  for (
    const [fields, error] of [
      [{ ...COMPLETE_INTIMATE_REPORT, subject_role: "" }, "Say who is in the image."],
      [{ ...COMPLETE_INTIMATE_REPORT, email: "  " }, "Give an email address"],
      [{ subject_role: "subject", email: "me@example.com", details: "" }, "Confirm the statement"],
      [{ ...COMPLETE_INTIMATE_REPORT, email: "nope" }, "doesn&#39;t look like an email address"],
    ] as const
  ) {
    const deps = intimateDeps();
    const response = await sendReport(deps, INTIMATE_PATH, fields);
    assertEquals(response.status, 400, JSON.stringify(fields));
    const html = await response.text();
    assertStringIncludes(html, 'role="alert"');
    assertStringIncludes(html, error);
    assertEquals(deps.intimateImageReports, []);
  }
});

Deno.test("an intimate image Report from a form never fetched is never dropped in silence", async () => {
  const deps = intimateDeps();
  const response = await handleShareLinkRequest(
    postForm(INTIMATE_PATH, { ...COMPLETE_INTIMATE_REPORT, form_token: "forged" }),
    deps,
  );
  assertEquals(response.status, 400);
  assertStringIncludes(await response.text(), "Please send it again.");
  assertEquals(deps.intimateImageReports, []);
});

Deno.test("an intimate image Report about an Entry its link doesn't reach is the one 404", async () => {
  const deps = intimateDeps();
  for (const path of [`/intimate-image/${DEAD_TOKEN}/${ROUTE_66_ID}`, `/intimate-image/${TOKEN}/${CURRY_ID}`, `/intimate-image/${TOKEN}`, `${INTIMATE_PATH}/extra`]) {
    const response = await handleShareLinkRequest(request(path), deps);
    assertEquals(response.status, 404, path);
  }
});

Deno.test("an Entry's page rules a faint line between its Fields, leaving its Place out of them", async () => {
  const html = await entryPageHtml(
    fakeDeps({
      [TOKEN]: placesList({
        latitude: 51.505,
        longitude: -0.0911,
        name: "Padella",
        address: "6 Southwark St, London SE1 1TQ",
      }),
    }),
    ROUTE_66_ID,
  );
  const fields = html.slice(html.indexOf('<dl class="fields">'), html.indexOf("</dl>"));
  assertStringIncludes(fields, "<dt>Notes</dt>");
  assert(!fields.includes("<dt>Place</dt>"));
  assertStringIncludes(html, "<dl><dt>Place</dt>");
  assertStringIncludes(html, ".fields dd + dt { margin-top: 16px; padding-top: 16px; border-top: 1px solid #D9D9D9; }");
});

Deno.test("a Field's name, a legend and a form's label are bold headings in the page's text colour", async () => {
  const html = await (await handleShareLinkRequest(request(`/report/${TOKEN}`), fakeDeps())).text();
  assertStringIncludes(html, "dt, legend, .label { font-size: 16px; font-weight: 700; }");
  assert(!html.includes("text-transform"));
  assert(!html.includes("letter-spacing"));
});
