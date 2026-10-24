// The Share Link pages' request handling (#89, #90) and Profiles' (#91), independent of the Workers
// runtime and of Supabase: resolving a token or a Handle and signing Photos are `deps` functions, so routing and rendering
// are testable with fakes and no network, mirroring the Edge Functions' `handle*Request(req, deps)`.
// `index.ts` wires the real ones in.
import {
  listPageEntries,
  mainPhoto,
  MAX_REPORT_DETAILS,
  type PhotoUrls,
  profileName,
  profilePhotoIds,
  renderCopyrightPage,
  renderEntryPage,
  renderErrorPage,
  renderIntimateImageFormPage,
  renderIntimateImageReceivedPage,
  renderNotFoundPage,
  renderNotOnAppStorePage,
  renderProfilePage,
  renderReportEmailAddedPage,
  renderReportFormPage,
  renderReportReceivedPage,
  renderSharedListPage,
  type ReportBackLink,
  type ShareLinkPageLinks,
} from "./render.ts";
import { fontAt } from "./fonts.ts";
import { formTokenIsValid, mintFormToken } from "./form_token.ts";
import {
  type Profile,
  REPORT_CATEGORIES,
  type ReportCategory,
  type SharedList,
} from "./types.ts";

/** A Report as the Share Link page sends it: the token proves the reporter can see the List. */
export interface SubmittedReport {
  token: string;
  /** Null for a Report on the List as a whole. */
  entryId: string | null;
  category: ReportCategory;
  /** The reporter's account of the problem, trimmed and never empty. */
  details: string;
  /** The visitor's address, as Cloudflare gave it (`CF-Connecting-IP`): kept 30 days, and what
   * the hourly limit counts. */
  reporterIp: string;
}

/** A Report as a Profile's page sends it: a Profile is public, so its Handle is all it takes. */
export interface SubmittedProfileReport {
  handle: string;
  category: ReportCategory;
  /** The reporter's account of the problem, trimmed and never empty. */
  details: string;
  /** As `SubmittedReport.reporterIp`. */
  reporterIp: string;
}

/** An intimate image Report as an Entry's page sends it (CONTEXT.md, Report; OSA s.20A). */
export interface SubmittedIntimateImageReport {
  token: string;
  entryId: string;
  subjectRole: "subject" | "acting_for_subject";
  /** The reporter confirming the s.20A declarations. */
  declared: boolean;
  email: string;
  /** Optional: trimmed, and empty when none was given. */
  details: string;
  /** As `SubmittedReport.reporterIp`. */
  reporterIp: string;
}

/** What sending a Report came to (`submit-web-report`): its id; nothing, because a limit dropped
 * it; nothing, because the Share Link, Entry or Handle reaches nothing any more; or nothing,
 * because the database couldn't accept an input, and why. */
export type ReportOutcome =
  | { kind: "recorded"; reportId: string }
  | { kind: "dropped" }
  | { kind: "dead_link" }
  | { kind: "invalid"; message: string };

export interface ShareLinkDeps {
  /** The List a Share Link token currently reaches, or null when it reaches none -- revoked,
   * Private, deleted or never issued, all the same answer (`open_share_link`'s 'CT010'). Throws
   * only when the lookup itself failed. */
  openShareLink(token: string): Promise<SharedList | null>;
  /** The Profile a Handle addresses, or null when no Account holds it (`load_profile`'s 'CT010',
   * the dead Share Link's answer). Throws only when the lookup itself failed. */
  loadProfile(handle: string): Promise<Profile | null>;
  /** A short-lived signed URL per Photo id (`sign-photo-urls`), leaving out any it won't sign --
   * one deleted since `openShareLink` read it, say. A Share Link page's Photos are signed on the
   * strength of its `token`, so one regenerated or set Private since signs nothing (#111); a
   * Profile's, with no token, are only its picture and its Public Lists' icons. Throws only when
   * signing itself failed. */
  signPhotoUrls(photoIds: string[], token: string | null): Promise<PhotoUrls>;
  /** Sends a Report through a Share Link on to be recorded (`submit-web-report`): its id, or that
   * a limit dropped it, or the dead link when the token no longer reaches a List holding the
   * Entry. Throws only when saving itself failed. */
  submitReport(report: SubmittedReport): Promise<ReportOutcome>;
  /** Sends a Report on a Profile on likewise: the dead link when no Account holds the Handle.
   * Throws only when saving itself failed. */
  submitProfileReport(report: SubmittedProfileReport): Promise<ReportOutcome>;
  /** Sends an intimate image Report on: never dropped by a limit. The dead link when the token no
   * longer reaches a List holding the Entry. Throws only when saving itself failed. */
  submitIntimateImageReport(
    report: SubmittedIntimateImageReport,
  ): Promise<ReportOutcome>;
  /** Leaves the reporter's email address on their Report (`add_report_email`): "invalid" for one
   * that isn't an address, "not_found" for a Report that's unknown, too old, or already has one. */
  addReportEmail(
    reportId: string,
    email: string,
  ): Promise<"added" | "invalid" | "not_found">;
  /** The Worker's key for Report forms' tokens (form_token.ts). Empty drops every Report. */
  reportFormSecret: string;
  /** The time now, which a form token's age is measured against. */
  now(): Date;
  /** The origin those URLs are served from -- the Supabase project's -- and the only one the
   * pages may load images from. */
  photoOrigin: string;
  /** Curatr's App Store id, once it has one: the fallback for anyone without the app. */
  appStoreId: string | null;
  /** `<Team ID>.<bundle id>`: the app apple-app-site-association lets claim this domain's links. */
  appleAppId: string;
  /** A second subdomain's origin (`https://app.getcuratr.app`) the Watch link points at, or null to
   * point it at the page's own. iOS keeps a tap on a link to the page's own domain in Safari, even
   * one the app claims, so only a link to another domain can open the app from the page (#108).
   * That subdomain is this same Worker, serving nothing but Watch links and its own claim on them. */
  appLinkOrigin: string | null;
}

/** `new_share_link_token`'s shape: 24 random bytes, base64url, no padding. */
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{32}$/;

/** A Handle's shape, `^[a-z0-9_]{3,20}$`, in any case -- `load_profile` folds it. */
const HANDLE_PATTERN = /^[A-Za-z0-9_]{3,20}$/;

/** `/@<handle>`. */
const PROFILE_PATH_PATTERN = /^\/@([A-Za-z0-9_]{3,20})$/;

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** On every response, a List's page or the 404 alike. */
function pageHeaders(photoOrigin: string): Record<string, string> {
  return {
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
    // No JavaScript, ever (#14/#22): the page's own inline styles, its typeface and its Photos are
    // all it may load. Its one kind of form, a Report's, posts back here.
    "content-security-policy":
      `default-src 'none'; script-src 'none'; style-src 'unsafe-inline'; font-src 'self'; img-src ${photoOrigin}; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`,
  };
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
 * - `/@<handle>` -- an Account's Profile: its name and its Public Lists, each opening its Share
 *   Link.
 * - `/report/<token>[/<entry id>]` -- reporting the List, or one of its Entries (#93), with no
 *   Account. GET is the form; POST sends it.
 * - `/report/@<handle>` -- reporting a Profile itself, its name or Handle (#94).
 * - `/report/<token or @handle>/received/<report id>` -- confirming the Report arrived, and asking
 *   for an email address to tell the reporter what was decided. POST leaves it.
 * - `/copyright` -- where a copyright claim goes instead of a Report.
 * - `/.well-known/apple-app-site-association` -- the claim on the Share and Watch paths.
 * - `/fonts/muli-<weight>.v<n>.woff2` -- the app's typeface, which every page is set in (#110).
 *
 * Everything else is the uniform 404. On `appLinkOrigin`, only Watch links, the claim and the
 * typeface its fallback page is set in are served: it's where the Watch link points, never where
 * a page lives. The banner's `app-argument` names a List there too, but Safari hands that to the
 * installed app and never loads it. */
export async function handleShareLinkRequest(
  req: Request,
  deps: ShareLinkDeps,
): Promise<Response> {
  const url = new URL(req.url);
  const isReport = url.pathname.startsWith("/report/") ||
    url.pathname.startsWith("/intimate-image/");
  if (
    req.method !== "GET" && req.method !== "HEAD" &&
    !(isReport && req.method === "POST")
  ) {
    return new Response(null, {
      status: 405,
      headers: { allow: isReport ? "GET, HEAD, POST" : "GET, HEAD" },
    });
  }

  const headers = pageHeaders(deps.photoOrigin);
  const htmlResponse = (status: number, html: string) =>
    new Response(html, { status, headers });
  // The one answer for every link that reaches no List -- revoked, set Private, deleted, never
  // issued, or not a Share Link at all -- so a visitor can never learn which (#14).
  const notFound = () => htmlResponse(404, renderNotFoundPage());

  if (url.pathname === "/.well-known/apple-app-site-association") {
    return appSiteAssociation(deps.appleAppId);
  }
  const font = fontAt(url.pathname);
  if (font) {
    return new Response(font, {
      status: 200,
      // A path names one version of the file for good (see FONT_PATHS), so it never needs asking
      // for again.
      headers: {
        "content-type": "font/woff2",
        "cache-control": "public, max-age=31536000, immutable",
      },
    });
  }
  const isAppLinkOrigin = url.origin === deps.appLinkOrigin;
  if (isAppLinkOrigin && !url.pathname.startsWith("/watch/")) return notFound();
  if (url.pathname === "/copyright") {
    return htmlResponse(200, renderCopyrightPage());
  }
  if (url.pathname.startsWith("/intimate-image/")) {
    return await handleIntimateImageRequest(req, url, deps, htmlResponse, notFound);
  }
  if (isReport) {
    return await handleReportRequest(req, url, deps, htmlResponse, notFound);
  }

  if (url.pathname.startsWith("/@")) {
    const handle = PROFILE_PATH_PATTERN.exec(url.pathname)?.[1];
    if (handle === undefined) return notFound();

    let profile: Profile | null;
    try {
      profile = await deps.loadProfile(handle);
    } catch (error) {
      console.error("failed to load Profile", error);
      return htmlResponse(500, renderErrorPage());
    }
    if (profile === null) return notFound();

    const photoUrls = await signPhotos(deps, profilePhotoIds(profile), null);
    return htmlResponse(200, renderProfilePage(profile, photoUrls));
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

  const listPath = `/share/${token}`;
  const watchPath = `/watch/${token}`;
  const links: ShareLinkPageLinks = {
    listPath,
    watchUrl: `${deps.appLinkOrigin ?? ""}${watchPath}`,
    reportPath: `/report/${token}`,
    appBanner: deps.appStoreId === null ? null : {
      appStoreId: deps.appStoreId,
      appArgument: `${deps.appLinkOrigin ?? url.origin}${listPath}`,
    },
  };
  if (entryId === undefined) {
    // Each shown row's Main Photo; the rest of an Entry's Photos are its own page's.
    const photoUrls = await signPhotos(
      deps,
      listPageEntries(list).flatMap((entry) => mainPhoto(entry)?.id ?? []),
      token,
    );
    return htmlResponse(200, renderSharedListPage(list, links, photoUrls));
  }

  // Any Entry the List holds, the ones past the List page's cap included -- but only those, so a
  // Share Link reaches nothing outside its own List.
  const entry = list.entries.find((e) =>
    e.id.toLowerCase() === entryId.toLowerCase()
  );
  if (entry === undefined) return notFound();
  // `open_share_link` already leaves out deleted Photos and deleted Fields' ones, so every Photo
  // the Entry holds is one its page shows.
  const photoUrls = await signPhotos(
    deps,
    entry.photos.map((p) => p.id),
    token,
  );
  return htmlResponse(200, renderEntryPage(list, entry, links, photoUrls));
}

/** What a Report page is about: a List or one of its Entries, through a Share Link token, or a
 * Profile, through its Handle. */
interface ReportTarget {
  /** `/report/<token>[/<entry id>]` or `/report/@<handle>`: where the form posts. */
  path: string;
  /** `/report/<token>` or `/report/@<handle>`: what the confirmation sits under, the Entry's
   * included. */
  root: string;
  about: "list" | "entry" | "profile";
  /** The page being reported, which the form goes back to. */
  backPath: string;
  /** What a form token for this form is minted over: the Share Link and Entry, or the Handle. */
  formSubject: string;
  /** Where the confirmation goes back to: the List, or the Profile. */
  back: ReportBackLink;
  /** For an Entry, where its intimate image Report is made; null otherwise. */
  intimateImagePath: string | null;
  /** The name the form shows, or null when there's nothing to report -- the uniform 404. Throws
   * only when the lookup itself failed. */
  subjectName(): Promise<string | null>;
  /** Sends the Report on, as from `reporterIp`. */
  submit(
    category: ReportCategory,
    details: string,
    reporterIp: string,
  ): Promise<ReportOutcome>;
}

/** The Report pages: `/report/<token>[/<entry id>]` for a List or an Entry, `/report/@<handle>`
 * for a Profile, each with a `/received/<report id>` confirmation. A form, or a Report sent from
 * one, for a token that reaches no List -- an Entry its List doesn't hold, a Handle no Account
 * holds -- is the uniform 404, as the page itself would be. */
async function handleReportRequest(
  req: Request,
  url: URL,
  deps: ShareLinkDeps,
  htmlResponse: (status: number, html: string) => Response,
  notFound: () => Response,
): Promise<Response> {
  const [, subject, ...rest] = url.pathname.split("/").slice(1);
  const isReceived = rest.length === 2 && rest[0] === "received";
  if (!isReceived && rest.length > 1) return notFound();
  const target = reportTarget(
    deps,
    subject ?? "",
    isReceived ? null : rest[0] ?? null,
  );
  if (target === null) return notFound();

  if (isReceived) {
    const reportId = rest[1];
    if (!UUID_PATTERN.test(reportId)) return notFound();
    const action = `${target.root}/received/${reportId}`;
    if (req.method !== "POST") {
      return htmlResponse(
        200,
        renderReportReceivedPage({
          action,
          back: target.back,
          email: "",
          error: null,
        }),
      );
    }
    const email = String((await formFields(req)).get("email") ?? "").trim();
    let outcome: Awaited<ReturnType<ShareLinkDeps["addReportEmail"]>>;
    try {
      outcome = email === ""
        ? "invalid"
        : await deps.addReportEmail(reportId, email);
    } catch (error) {
      console.error("failed to add a Report's email", error);
      return htmlResponse(500, renderErrorPage());
    }
    if (outcome === "not_found") return notFound();
    if (outcome === "invalid") {
      return htmlResponse(
        400,
        renderReportReceivedPage({
          action,
          back: target.back,
          email,
          error: "That doesn't look like an email address.",
        }),
      );
    }
    return htmlResponse(200, renderReportEmailAddedPage(email, target.back));
  }

  // The visitor's address. Cloudflare sets it on every request that reaches a deployed Worker,
  // and replaces any a visitor sent; `wrangler dev` sets it locally.
  const visitorIp = req.headers.get("cf-connecting-ip") ?? "";

  const form = async (
    status: number,
    fields: { category: string; details: string; error: string | null },
  ) => {
    let name: string | null;
    try {
      name = await target.subjectName();
    } catch (error) {
      console.error("failed to look up what's being reported", error);
      return htmlResponse(500, renderErrorPage());
    }
    if (name === null) return notFound();
    return htmlResponse(
      status,
      renderReportFormPage({
        subjectName: name,
        about: target.about,
        action: target.path,
        backPath: target.backPath,
        formToken: await mintFormToken(
          deps.reportFormSecret,
          target.formSubject,
          visitorIp,
          deps.now(),
        ),
        intimateImagePath: target.intimateImagePath,
        ...fields,
      }),
    );
  };

  if (req.method !== "POST") {
    return await form(200, { category: "", details: "", error: null });
  }

  const fields = await formFields(req);
  const category = String(fields.get("category") ?? "");
  const details = String(fields.get("details") ?? "").trim();
  if (!isReportCategory(category)) {
    return await form(400, {
      category,
      details,
      error: "Choose what's wrong.",
    });
  }
  const error = details === ""
    ? "Tell us what the problem is."
    : details.length > MAX_REPORT_DETAILS
    ? `Keep it under ${MAX_REPORT_DETAILS} characters.`
    : null;
  if (error !== null) return await form(400, { category, details, error });

  // Post/redirect/get, so reloading the confirmation doesn't send the Report again.
  const confirm = (reportId: string) =>
    new Response(null, {
      status: 303,
      headers: {
        location: `${target.root}/received/${reportId}`,
        "cache-control": "no-store",
      },
    });
  // A Report from a form this visitor never fetched -- or fetched over a day ago, or from another
  // address -- is almost certainly a bot's (#24, §4). It's dropped without a word: the visitor is
  // told it arrived, under an id no Report has, so nothing here tells a bot it was caught.
  const dropped = () => confirm(crypto.randomUUID());

  const fetchedForm = visitorIp !== "" && await formTokenIsValid(
    deps.reportFormSecret,
    String(fields.get("form_token") ?? ""),
    target.formSubject,
    visitorIp,
    deps.now(),
  );
  if (!fetchedForm) return dropped();

  let outcome: ReportOutcome;
  try {
    outcome = await target.submit(category, details, visitorIp);
  } catch (error) {
    console.error("failed to submit a Report", error);
    return htmlResponse(500, renderErrorPage());
  }
  if (outcome.kind === "dead_link") return notFound();
  if (outcome.kind === "dropped") return dropped();
  // The form's own checks match the database's, so this is only ever a mismatch between them.
  if (outcome.kind === "invalid") {
    return await form(400, { category, details, error: "We couldn't accept that. Check it and try again." });
  }
  return confirm(outcome.reportId);
}

/** What `/report/<subject>[/<entry id>]` is about, or null for an address that can't be one. */
function reportTarget(
  deps: ShareLinkDeps,
  subject: string,
  entryId: string | null,
): ReportTarget | null {
  if (subject.startsWith("@")) {
    const handle = subject.slice(1).toLowerCase();
    if (!HANDLE_PATTERN.test(handle) || entryId !== null) return null;
    const profilePath = `/@${handle}`;
    return {
      path: `/report/@${handle}`,
      root: `/report/@${handle}`,
      about: "profile",
      backPath: profilePath,
      back: { path: profilePath, label: "Back to the Profile" },
      formSubject: `profile:${handle}`,
      intimateImagePath: null,
      subjectName: async () => {
        const profile = await deps.loadProfile(handle);
        return profile === null ? null : profileName(profile);
      },
      submit: (category, details, reporterIp) =>
        deps.submitProfileReport({ handle, category, details, reporterIp }),
    };
  }

  const token = subject;
  if (!TOKEN_PATTERN.test(token)) return null;
  if (entryId !== null && !UUID_PATTERN.test(entryId)) return null;
  const listPath = `/share/${token}`;
  return {
    path: entryId === null ? `/report/${token}` : `/report/${token}/${entryId}`,
    root: `/report/${token}`,
    about: entryId === null ? "list" : "entry",
    backPath: entryId === null ? listPath : `${listPath}/${entryId}`,
    back: { path: listPath, label: "Back to the List" },
    formSubject: entryId === null
      ? `share:${token}`
      : `share:${token}/${entryId.toLowerCase()}`,
    intimateImagePath: entryId === null ? null : `/intimate-image/${token}/${entryId}`,
    subjectName: async () => {
      const list = await deps.openShareLink(token);
      if (list === null) return null;
      if (entryId === null) return list.details.name;
      return list.entries.find((e) =>
        e.id.toLowerCase() === entryId.toLowerCase()
      )?.name ?? null;
    },
    submit: (category, details, reporterIp) =>
      deps.submitReport({ token, entryId, category, details, reporterIp }),
  };
}

/** `/intimate-image/<token>/<entry id>`: an intimate image Report on one Entry, through its Share
 * Link, and `/received` under it. A token or Entry that reaches nothing is the uniform 404. Unlike
 * other web Reports, one is never dropped without a word: from a form this visitor didn't fetch, it
 * asks them to send it again (the moderation playbook's D13 policy). */
async function handleIntimateImageRequest(
  req: Request,
  url: URL,
  deps: ShareLinkDeps,
  htmlResponse: (status: number, html: string) => Response,
  notFound: () => Response,
): Promise<Response> {
  const [, token, entryId, ...rest] = url.pathname.split("/").slice(1);
  if (
    !TOKEN_PATTERN.test(token ?? "") || !UUID_PATTERN.test(entryId ?? "") ||
    rest.length > 1 || (rest.length === 1 && rest[0] !== "received")
  ) {
    return notFound();
  }
  const path = `/intimate-image/${token}/${entryId}`;
  const listPath = `/share/${token}`;
  if (rest.length === 1) {
    return htmlResponse(
      200,
      renderIntimateImageReceivedPage({ path: listPath, label: "Back to the List" }),
    );
  }

  const visitorIp = req.headers.get("cf-connecting-ip") ?? "";
  const formSubject = `intimate:${token}/${entryId.toLowerCase()}`;
  type Fields = {
    subjectRole: string;
    email: string;
    details: string;
    declared: boolean;
    error: string | null;
  };
  const form = async (status: number, fields: Fields) => {
    let name: string | null;
    try {
      const list = await deps.openShareLink(token);
      name = list?.entries.find((e) => e.id.toLowerCase() === entryId.toLowerCase())?.name ?? null;
    } catch (error) {
      console.error("failed to look up what's being reported", error);
      return htmlResponse(500, renderErrorPage());
    }
    if (name === null) return notFound();
    return htmlResponse(
      status,
      renderIntimateImageFormPage({
        subjectName: name,
        action: path,
        backPath: `${listPath}/${entryId}`,
        formToken: await mintFormToken(deps.reportFormSecret, formSubject, visitorIp, deps.now()),
        ...fields,
      }),
    );
  };

  if (req.method !== "POST") {
    return await form(200, { subjectRole: "", email: "", details: "", declared: false, error: null });
  }

  const posted = await formFields(req);
  const fields: Fields = {
    subjectRole: String(posted.get("subject_role") ?? ""),
    email: String(posted.get("email") ?? "").trim(),
    details: String(posted.get("details") ?? "").trim(),
    declared: posted.get("declared") !== null,
    error: null,
  };
  const subjectRole = fields.subjectRole;
  const error = subjectRole !== "subject" && subjectRole !== "acting_for_subject"
    ? "Say who is in the image."
    : fields.email === ""
    ? "Give an email address, so we can tell you what we did."
    : fields.details.length > MAX_REPORT_DETAILS
    ? `Keep it under ${MAX_REPORT_DETAILS} characters.`
    : !fields.declared
    ? "Confirm the statement at the end of the form."
    : null;
  if (error !== null) return await form(400, { ...fields, error });

  const fetchedForm = visitorIp !== "" && await formTokenIsValid(
    deps.reportFormSecret,
    String(posted.get("form_token") ?? ""),
    formSubject,
    visitorIp,
    deps.now(),
  );
  if (!fetchedForm) {
    return await form(400, { ...fields, error: "This form has expired. Please send it again." });
  }

  let outcome: ReportOutcome;
  try {
    outcome = await deps.submitIntimateImageReport({
      token,
      entryId,
      subjectRole: subjectRole as SubmittedIntimateImageReport["subjectRole"],
      declared: true,
      email: fields.email,
      details: fields.details,
      reporterIp: visitorIp,
    });
  } catch (error) {
    console.error("failed to submit an intimate image Report", error);
    return htmlResponse(500, renderErrorPage());
  }
  if (outcome.kind === "dead_link") return notFound();
  if (outcome.kind === "invalid") {
    return await form(400, { ...fields, error: "That doesn't look like an email address." });
  }
  if (outcome.kind === "dropped") {
    console.error("an intimate image Report was dropped, which should never happen");
    return htmlResponse(500, renderErrorPage());
  }
  return new Response(null, {
    status: 303,
    headers: { location: `${path}/received`, "cache-control": "no-store" },
  });
}

function isReportCategory(value: string): value is ReportCategory {
  return (REPORT_CATEGORIES as readonly string[]).includes(value);
}

/** A form's fields, or none at all for a body that isn't one. */
async function formFields(req: Request): Promise<FormData> {
  try {
    return await req.formData();
  } catch {
    return new FormData();
  }
}

/** Signed URLs for the Photos a page is about to show. Asked for only once the token has reached
 * a List, and only for that List's Photos, so a dead link signs nothing. A failure to sign leaves
 * the page up with empty tiles: the List's text is worth showing without its Photos. */
async function signPhotos(
  deps: ShareLinkDeps,
  photoIds: string[],
  token: string | null,
): Promise<PhotoUrls> {
  if (photoIds.length === 0) return {};
  try {
    return await deps.signPhotoUrls(photoIds, token);
  } catch (error) {
    console.error("failed to sign Photo URLs", error);
    return {};
  }
}

function appStoreUrl(appStoreId: string): string {
  return `https://apps.apple.com/app/id${appStoreId}`;
}
