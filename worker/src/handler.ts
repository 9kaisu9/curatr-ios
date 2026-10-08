// The Share Link pages' request handling (#89), independent of the Workers runtime and of
// Supabase: resolving a token is a `deps` function, so routing and rendering are testable with a
// fake and no network, mirroring the Edge Functions' `handle*Request(req, deps)`. `index.ts` wires
// the real lookup in.
import {
  renderEntryPage,
  renderErrorPage,
  renderNotFoundPage,
  renderNotOnAppStorePage,
  renderSharedListPage,
  type ShareLinkPageLinks,
} from "./render.ts";
import type { SharedList } from "./types.ts";

export interface ShareLinkDeps {
  /** The List a Share Link token currently reaches, or null when it reaches none -- revoked,
   * Private, deleted or never issued, all the same answer (`open_share_link`'s 'CT010'). Throws
   * only when the lookup itself failed. */
  openShareLink(token: string): Promise<SharedList | null>;
  /** Curatr's App Store id, once it has one: the fallback for anyone without the app. */
  appStoreId: string | null;
  /** `<Team ID>.<bundle id>`: the app apple-app-site-association lets claim this domain's links. */
  appleAppId: string;
}

/** `new_share_link_token`'s shape: 24 random bytes, base64url, no padding. */
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{32}$/;

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** On every response, a List's page or the 404 alike. */
const PAGE_HEADERS = {
  "content-type": "text/html; charset=utf-8",
  // Live per request (#35/#37): a List set Private or a link regenerated must stop showing at
  // once, which no cached copy -- the browser's or Cloudflare's -- would respect.
  "cache-control": "no-store",
  // Curatr Lists stay out of search results (#14). The page carries the meta tag too; this covers
  // crawlers that only read headers.
  "x-robots-tag": "noindex, nofollow",
  // The token is the Share Link's whole secret and sits in this page's URL, so following any
  // link off it must not hand that URL on.
  "referrer-policy": "no-referrer",
  // No JavaScript, ever (#14/#22): the page's own inline styles and https images are all it may
  // load.
  "content-security-policy":
    "default-src 'none'; script-src 'none'; style-src 'unsafe-inline'; img-src https:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
};

function htmlResponse(status: number, html: string): Response {
  return new Response(html, { status, headers: PAGE_HEADERS });
}

/** The one answer for every link that reaches no List -- revoked, set Private, deleted, never
 * issued, or not a Share Link at all -- so a visitor can never learn which (#14). */
function notFound(): Response {
  return htmlResponse(404, renderNotFoundPage());
}

/** Lets the app open `/share/<token>` and `/watch/<token>` as Universal Links. Inert until the
 * app carries the Associated Domains entitlement for this domain, which needs the paid Developer
 * Program (#10) -- till then every link simply opens here. */
function appSiteAssociation(appleAppId: string): Response {
  return new Response(
    JSON.stringify({
      applinks: {
        details: [{
          appIDs: [appleAppId],
          components: [{ "/": "/share/*" }, { "/": "/watch/*" }],
        }],
      },
    }),
    { status: 200, headers: { "content-type": "application/json" } },
  );
}

/** Handles one request to the Share Link domain:
 *
 * - `/share/<token>` -- a List's page: its Entries, one row each.
 * - `/share/<token>/<entry id>` -- one of those Entries, with every Field.
 * - `/watch/<token>` -- the page's Watch link. Once Universal Links are live, the app opens it
 *   instead (when tapped anywhere but this domain's own pages -- see `ShareLinkPageLinks`);
 *   reaching here means it didn't, so it goes on to the App Store. There's no web sign-up:
 *   Watching happens in the app only (#89).
 * - `/.well-known/apple-app-site-association` -- the claim on those two paths.
 *
 * Everything else is the uniform 404. */
export async function handleShareLinkRequest(
  req: Request,
  deps: ShareLinkDeps,
): Promise<Response> {
  if (req.method !== "GET" && req.method !== "HEAD") {
    return new Response(null, { status: 405, headers: { allow: "GET, HEAD" } });
  }

  const url = new URL(req.url);
  if (url.pathname === "/.well-known/apple-app-site-association") {
    return appSiteAssociation(deps.appleAppId);
  }

  const segments = url.pathname.split("/").slice(1);
  const [route, token, entryId] = segments;
  if (
    segments.length < 2 || segments.length > 3 || !TOKEN_PATTERN.test(token) ||
    (entryId !== undefined && !UUID_PATTERN.test(entryId))
  ) {
    return notFound();
  }

  if (route === "watch") {
    if (entryId !== undefined) return notFound();
    if (deps.appStoreId === null) {
      return htmlResponse(200, renderNotOnAppStorePage());
    }
    return new Response(null, {
      status: 302,
      headers: {
        location: appStoreUrl(deps.appStoreId),
        "cache-control": "no-store",
      },
    });
  }
  if (route !== "share") return notFound();

  let list: SharedList | null;
  try {
    list = await deps.openShareLink(token);
  } catch (error) {
    console.error("failed to open Share Link", error);
    return htmlResponse(500, renderErrorPage());
  }
  if (list === null) return notFound();

  const links: ShareLinkPageLinks = {
    listPath: `/share/${token}`,
    watchPath: `/watch/${token}`,
    appBanner: deps.appStoreId === null ? null : {
      appStoreId: deps.appStoreId,
      appArgument: `${url.origin}/watch/${token}`,
    },
  };
  if (entryId === undefined) {
    return htmlResponse(200, renderSharedListPage(list, links));
  }

  // Any Entry the List holds, the ones past the List page's cap included -- but only those, so a
  // Share Link reaches nothing outside its own List.
  const entry = list.entries.find((e) =>
    e.id.toLowerCase() === entryId.toLowerCase()
  );
  if (entry === undefined) return notFound();
  return htmlResponse(200, renderEntryPage(list, entry, links));
}

function appStoreUrl(appStoreId: string): string {
  return `https://apps.apple.com/app/id${appStoreId}`;
}
