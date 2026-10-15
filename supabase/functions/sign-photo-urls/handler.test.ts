// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (SignPhotoUrlsDeps) with nothing to await; each test overrides only the fields it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import {
  handleSignPhotoUrlsRequest,
  MAX_PHOTO_IDS,
  SIGNED_URL_TTL_SECONDS,
  type SignPhotoUrlsDeps,
} from "./handler.ts";

/** A Public List's icon or a profile picture: signed without a token. */
const PUBLIC_ID = "0f8fad5b-d9cb-469f-a165-70867728950e";
const PRIVATE_ID = "7c9e6679-7425-40de-944b-e07fc1f90ae7";
/** A live Photo in the List `CURRENT_TOKEN` opens. */
const SHARED_ID = "3b241101-e2bb-4255-8caf-4136c566a962";
const CURRENT_TOKEN = "AbCdEfGhIjKlMnOpQrStUvWxYz012-_9";
const OLD_TOKEN = "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz";
/** A live Photo in the List `GRANT_TOKEN` opens, to whoever presents `INVITEE_AUTH` -- or to
 * anyone, until it's claimed. */
const GRANTED_ID = "9a1b2c3d-4e5f-4061-8172-839405a6b7c8";
const GRANT_TOKEN = "GrAnTlInKtOkEn0123456789-_abcdef";
const INVITEE_AUTH = "Bearer invitee-jwt";

function fakeDeps(
  overrides: Partial<SignPhotoUrlsDeps> = {},
): SignPhotoUrlsDeps & {
  signCalls: { objectNames: string[]; expiresIn: number }[];
  publicLookups: string[][];
  grantLookups: { token: string; authorization: string | null }[];
} {
  const signCalls: { objectNames: string[]; expiresIn: number }[] = [];
  const publicLookups: string[][] = [];
  const grantLookups: { token: string; authorization: string | null }[] = [];
  return {
    publicPhotoIds: async (ids) => {
      publicLookups.push(ids);
      return ids.filter((id) => id === PUBLIC_ID);
    },
    shareLinkPhotoIds: async (token, ids) =>
      token === CURRENT_TOKEN ? ids.filter((id) => id === SHARED_ID) : [],
    grantLinkPhotoIds: async (token, ids, authorization) => {
      grantLookups.push({ token, authorization });
      return token === GRANT_TOKEN && authorization === INVITEE_AUTH
        ? ids.filter((id) => id === GRANTED_ID)
        : [];
    },
    createSignedUrls: async (objectNames, expiresIn) => {
      signCalls.push({ objectNames, expiresIn });
      return Object.fromEntries(
        objectNames.map((
          name,
        ) => [name, `https://storage.test/${name}?token=t`]),
      );
    },
    signCalls,
    publicLookups,
    grantLookups,
    ...overrides,
  };
}

function postRequest(
  body: unknown,
  headers: Record<string, string> = {},
): Request {
  return new Request("https://example.com/sign-photo-urls", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body),
  });
}

Deno.test("rejects a non-POST request without signing anything", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    new Request("https://example.com/sign-photo-urls", { method: "GET" }),
    deps,
  );
  assertEquals(response.status, 405);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("rejects a body that isn't JSON", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    new Request("https://example.com/sign-photo-urls", {
      method: "POST",
      body: "nope",
    }),
    deps,
  );
  assertEquals(response.status, 400);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("rejects a body without a photo_ids array of uuids", async () => {
  for (
    const body of [{}, { photo_ids: "x" }, { photo_ids: [1] }, {
      photo_ids: ["not-a-uuid"],
    }]
  ) {
    const deps = fakeDeps();
    const response = await handleSignPhotoUrlsRequest(postRequest(body), deps);
    assertEquals(response.status, 400, JSON.stringify(body));
    assertEquals(deps.signCalls.length, 0);
  }
});

Deno.test("rejects more Photos than one page could ever show", async () => {
  const deps = fakeDeps();
  const ids = Array.from(
    { length: MAX_PHOTO_IDS + 1 },
    () => crypto.randomUUID(),
  );
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ photo_ids: ids }),
    deps,
  );
  assertEquals(response.status, 400);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("without a token, signs only Public List icons and profile pictures, for fifteen minutes, needing no Account", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ photo_ids: [PUBLIC_ID, PRIVATE_ID] }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    urls: { [PUBLIC_ID]: `https://storage.test/${PUBLIC_ID}?token=t` },
  });
  assertEquals(deps.signCalls, [{
    objectNames: [PUBLIC_ID],
    expiresIn: SIGNED_URL_TTL_SECONDS,
  }]);
  assertEquals(SIGNED_URL_TTL_SECONDS, 15 * 60);
});

Deno.test("answers a Photo that isn't public exactly as one that doesn't exist: absent", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ photo_ids: [PRIVATE_ID, crypto.randomUUID()] }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { urls: {} });
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("treats uuids case-insensitively, as Postgres does", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ photo_ids: [PUBLIC_ID.toUpperCase()] }),
    deps,
  );
  assertEquals(await response.json(), {
    urls: { [PUBLIC_ID]: `https://storage.test/${PUBLIC_ID}?token=t` },
  });
});

Deno.test("reports a failed lookup as a server error, not as an empty answer", async () => {
  const deps = fakeDeps({
    publicPhotoIds: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ photo_ids: [PUBLIC_ID] }),
    deps,
  );
  assertEquals(response.status, 500);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("with a Share Link token, signs only the Photos of the List that token opens now", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({
      token: CURRENT_TOKEN,
      photo_ids: [SHARED_ID, PUBLIC_ID, PRIVATE_ID],
    }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    urls: { [SHARED_ID]: `https://storage.test/${SHARED_ID}?token=t` },
  });
  assertEquals(deps.signCalls, [{
    objectNames: [SHARED_ID],
    expiresIn: SIGNED_URL_TTL_SECONDS,
  }]);
  assertEquals(
    deps.publicLookups,
    [],
    "a token never falls back to the token-less path",
  );
});

Deno.test("a regenerated or Private List's old token signs nothing, even ids from its old page", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ token: OLD_TOKEN, photo_ids: [SHARED_ID] }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { urls: {} });
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("rejects a token that isn't shaped like a Share Link's", async () => {
  for (
    const token of [
      42,
      "",
      "short",
      `${CURRENT_TOKEN}x`,
      "a/b+c=" + "x".repeat(26),
    ]
  ) {
    const deps = fakeDeps();
    const response = await handleSignPhotoUrlsRequest(
      postRequest({ token, photo_ids: [SHARED_ID] }),
      deps,
    );
    assertEquals(response.status, 400, JSON.stringify(token));
    assertEquals(deps.signCalls.length, 0);
  }
});

Deno.test("reports a failed Share Link lookup as a server error", async () => {
  const deps = fakeDeps({
    shareLinkPhotoIds: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ token: CURRENT_TOKEN, photo_ids: [SHARED_ID] }),
    deps,
  );
  assertEquals(response.status, 500);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("with a grant-link token, signs only what that link opens to the caller, asking as the caller", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest(
      {
        grant_link_token: GRANT_TOKEN,
        photo_ids: [GRANTED_ID, PUBLIC_ID, SHARED_ID],
      },
      { authorization: INVITEE_AUTH },
    ),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    urls: { [GRANTED_ID]: `https://storage.test/${GRANTED_ID}?token=t` },
  });
  assertEquals(deps.grantLookups, [{
    token: GRANT_TOKEN,
    authorization: INVITEE_AUTH,
  }]);
  assertEquals(deps.signCalls, [{
    objectNames: [GRANTED_ID],
    expiresIn: SIGNED_URL_TTL_SECONDS,
  }]);
  assertEquals(
    deps.publicLookups,
    [],
    "a grant-link never falls back to the token-less path",
  );
});

Deno.test("a grant-link that opens nothing to this caller signs nothing", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ grant_link_token: GRANT_TOKEN, photo_ids: [GRANTED_ID] }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { urls: {} });
  assertEquals(deps.grantLookups, [{
    token: GRANT_TOKEN,
    authorization: null,
  }]);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("rejects a grant-link token that isn't shaped like one, or one sent alongside a Share Link token", async () => {
  for (
    const body of [
      { grant_link_token: "short", photo_ids: [GRANTED_ID] },
      { grant_link_token: 42, photo_ids: [GRANTED_ID] },
      {
        grant_link_token: GRANT_TOKEN,
        token: CURRENT_TOKEN,
        photo_ids: [GRANTED_ID],
      },
    ]
  ) {
    const deps = fakeDeps();
    const response = await handleSignPhotoUrlsRequest(postRequest(body), deps);
    assertEquals(response.status, 400, JSON.stringify(body));
    assertEquals(deps.grantLookups.length, 0);
    assertEquals(deps.signCalls.length, 0);
  }
});

Deno.test("reports a failed grant-link lookup as a server error", async () => {
  const deps = fakeDeps({
    grantLinkPhotoIds: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleSignPhotoUrlsRequest(
    postRequest({ grant_link_token: GRANT_TOKEN, photo_ids: [GRANTED_ID] }),
    deps,
  );
  assertEquals(response.status, 500);
  assertEquals(deps.signCalls.length, 0);
});

Deno.test("asked for thumbnails, signs each eligible Photo's thumbnail, still keyed by the Photo", async () => {
  const deps = fakeDeps();
  const response = await handleSignPhotoUrlsRequest(
    postRequest({
      token: CURRENT_TOKEN,
      photo_ids: [SHARED_ID, PRIVATE_ID],
      rendition: "thumbnail",
    }),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    urls: { [SHARED_ID]: `https://storage.test/${SHARED_ID}.thumb?token=t` },
  });
  assertEquals(deps.signCalls, [{
    objectNames: [`${SHARED_ID}.thumb`],
    expiresIn: SIGNED_URL_TTL_SECONDS,
  }]);
});

Deno.test("rejects a rendition that isn't full or thumbnail", async () => {
  for (const rendition of ["original", 1, null]) {
    const deps = fakeDeps();
    const response = await handleSignPhotoUrlsRequest(
      postRequest({ token: CURRENT_TOKEN, photo_ids: [SHARED_ID], rendition }),
      deps,
    );
    assertEquals(response.status, 400, JSON.stringify(rendition));
    assertEquals(deps.signCalls.length, 0);
  }
});
