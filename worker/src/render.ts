// The Share Link pages' HTML: server-rendered, with no client-side JavaScript at all (#14/#22).
// They read a List as the app does. The List page is the app's Entry list -- a row per Entry, its
// Main Photo, Name and Rating -- in the one fixed order the Share Link page has; each row links to
// that Entry's page, which is the app's read-only Entry screen: every Field, "—" for one it holds
// nothing for, "Yes"/"No", "Unrated", Options joined with commas, retired Options still shown,
// deleted Fields gone, and below them the Entry's Place, opening Apple or Google Maps. Formats are one
// fixed English style, since the page has no device locale to follow. A Photo -- the Main Photo or a Photo Field's -- shows through a short-lived signed URL
// (#90); one with no URL is the app's empty tile.
import { FONT_PATHS } from "./fonts.ts";
import type {
  FieldType,
  Profile,
  ProfileList,
  ProfileSummary,
  ReportCategory,
  SharedList,
  SharedListEntry,
  SharedListField,
  SharedListPhoto,
  SharedListPlace,
  SharedListValue,
} from "./types.ts";

/** A signed URL per Photo id, for the Photos a page shows. A Photo absent from it -- unsigned,
 * deleted, its bytes not uploaded yet -- shows as the empty tile. */
export type PhotoUrls = Record<string, string>;

/** Escapes text for HTML content and double-quoted attributes. Every string that came from a
 * List -- its name, an Entry's Name, a Text value, an Option -- passes through this. */
export function escapeHtml(text: string): string {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

const MONTHS = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

/** A Date value is a calendar day with no time zone, so it's formatted from its own digits --
 * never through `Date`, which would shift it a day for anyone west of UTC. */
function formatCalendarDay(day: string): string | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!match) return null;
  return `${Number(match[3])} ${MONTHS[Number(match[2]) - 1]} ${match[1]}`;
}

const numberFormat = new Intl.NumberFormat("en", { maximumFractionDigits: 10 });

/** 0.0 to 10.0 to one decimal, as the app shows it. */
function formatRating(rating: number | null): string {
  return rating === null ? "Unrated" : rating.toFixed(1);
}

/** One Field's values on one Entry, as the app's read-only Entry screen shows them, or null when
 * the Entry holds nothing for it. A Photo Field's Photos are `fieldValue`'s to show. */
function formatValues(
  field: SharedListField,
  values: SharedListValue[],
): string | null {
  const optionName = (id: string | null) =>
    field.options.find((option) => option.id === id)?.name;
  const first = values[0];
  if (!first) return null;
  const byType: Record<FieldType, () => string | null | undefined> = {
    text: () => first.text_value,
    number: () =>
      first.number_value === null
        ? null
        : numberFormat.format(first.number_value),
    date: () =>
      first.date_value === null ? null : formatCalendarDay(first.date_value),
    boolean: () =>
      first.boolean_value === null ? null : first.boolean_value ? "Yes" : "No",
    single_select: () => optionName(first.field_option_id),
    multi_select: () => {
      const names = values.map((value) => optionName(value.field_option_id))
        .filter((name): name is string => name !== undefined);
      return names.length === 0 ? null : names.join(", ");
    },
    photo: () => null,
  };
  return byType[field.type]() || null;
}

/** An Entry's Main Photo: the one Photo it holds outside any Field. */
export function mainPhoto(entry: SharedListEntry): SharedListPhoto | undefined {
  return entry.photos.find((photo) => photo.field_id === null);
}

/** A Photo in the app's tile: a black-bordered rounded square, the Photo filling it. Without a
 * URL, the app's empty tile instead: a photo glyph on white. Loaded eagerly, not lazily: the URL
 * lapses in 15 minutes, and a tile scrolled to after that would never load. */
function photoTile(
  size: "small" | "large",
  photo: SharedListPhoto | undefined,
  photoUrls: PhotoUrls,
): string {
  const url = photo && photoUrls[photo.id];
  if (url) {
    return `<span class="tile ${size}"><img src="${
      escapeHtml(url)
    }" alt=""></span>`;
  }
  return `<span class="tile ${size}" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="#D9D9D9" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="m21 16-4.5-4.5L7 19.5"/></svg></span>`;
}

/** A Field's name as the app shows it: "Field #N" for one left unnamed. */
function fieldLabel(field: SharedListField): string {
  const name = field.name.trim();
  return name === "" ? `Field #${field.position + 1}` : name;
}

/** One Field's value on the Entry page, as HTML: a Photo Field's Photos as a row of tiles, any
 * other Field's values as text, and "—" for a Field the Entry holds nothing for. */
function fieldValue(
  field: SharedListField,
  entry: SharedListEntry,
  photoUrls: PhotoUrls,
): string {
  if (field.type === "photo") {
    const photos = entry.photos.filter((photo) => photo.field_id === field.id);
    return photos.length === 0
      ? "—"
      : `<span class="tiles">${
        photos.map((photo) => photoTile("small", photo, photoUrls)).join("")
      }</span>`;
  }
  const text = formatValues(
    field,
    entry.values.filter((value) => value.field_id === field.id),
  );
  return escapeHtml(text ?? "—");
}

/** The app's `RatingBadge`, or "Unrated" -- a different state from zero. Nothing when the List
 * has turned Ratings off, though its Entries still hold them. */
function ratingBadge(
  entry: SharedListEntry,
  schema: SharedList["schema"],
): string {
  if (!schema.rating_enabled) return "";
  return `<span class="rating${entry.rating === null ? " unrated" : ""}">${
    formatRating(entry.rating)
  }</span>`;
}

/** The Favorite mark (#192) beside a Favorite's Name, and nothing for any other Entry. The glyph is
 * a placeholder mirroring the app's `FavoriteMark`, until #191 picks the real one for both. */
function favoriteMark(entry: SharedListEntry): string {
  return entry.favorite
    ? `<span class="favorite" role="img" aria-label="Favorite" title="Favorite">♥</span>`
    : "";
}

/** What a Place is called, as the app's `Place.title`: its name, else its address, else -- a spot
 * with neither -- "Dropped spot". */
function placeTitle(place: SharedListPlace): string {
  return place.name ?? place.address ?? "Dropped spot";
}

/** The line under the title: the address under a name, as the app's `Place.subtitle`. A Dropped
 * spot's coordinates too, which the app leaves to its map -- the page has none, and they're all
 * there is to say where it is. */
function placeSubtitle(place: SharedListPlace): string | null {
  if (place.name !== null) return place.address;
  if (place.address !== null) return null;
  return `${place.latitude.toFixed(5)}, ${place.longitude.toFixed(5)}`;
}

/** The Place pinned in Apple Maps -- the app opens Maps the same way -- labelled with its title. */
function appleMapsUrl(place: SharedListPlace): string {
  const url = new URL("https://maps.apple.com/");
  url.searchParams.set("ll", `${place.latitude},${place.longitude}`);
  url.searchParams.set("q", placeTitle(place));
  return url.href;
}

/** The Place pinned at its exact point in Google Maps. By point rather than by name, since a search
 * for the name could land on another branch of the same place. */
function googleMapsUrl(place: SharedListPlace): string {
  const url = new URL("https://www.google.com/maps/search/");
  url.searchParams.set("api", "1");
  url.searchParams.set("query", `${place.latitude},${place.longitude}`);
  return url.href;
}

/** The Entry's Place, shown exactly (CONTEXT.md, Place), never as an embedded map. Tapping it opens
 * a choice -- Apple Maps, Google Maps, or Cancel -- as a native popover, so the page still runs no
 * script; tapping outside it cancels too. A browser too old for popovers shows the choice inline.
 * Nothing for an Entry without a Place, as in the app, and nothing at all while the List has
 * Places off -- the server sends no Place then anyway. */
function placeItem(
  entry: SharedListEntry,
  schema: SharedList["schema"],
): string | null {
  const { place } = entry;
  if (!schema.places_enabled || place === null) return null;
  const subtitle = placeSubtitle(place);
  // One Place per Entry page, so one fixed id is enough.
  const sheet = "place-maps";
  return `<dt>Place</dt><dd><button type="button" class="place" popovertarget="${sheet}"><span class="place-title">${
    escapeHtml(placeTitle(place))
  }</span>${
    subtitle === null
      ? ""
      : `<span class="place-subtitle">${escapeHtml(subtitle)}</span>`
  }</button><div id="${sheet}" class="maps-sheet" popover><p class="label">Open in</p><a class="maps-app" href="${
    escapeHtml(appleMapsUrl(place))
  }">Apple Maps</a><a class="maps-app" href="${
    escapeHtml(googleMapsUrl(place))
  }">Google Maps</a><button type="button" class="maps-cancel" popovertarget="${sheet}" popovertargetaction="hide">Cancel</button></div></dd>`;
}

function entryRow(
  entry: SharedListEntry,
  schema: SharedList["schema"],
  links: ShareLinkPageLinks,
  photoUrls: PhotoUrls,
): string {
  return `<li><a class="entry-row" href="${
    escapeHtml(`${links.listPath}/${entry.id}`)
  }">${
    photoTile("small", mainPhoto(entry), photoUrls)
  }<span class="entry-name">${escapeHtml(entry.name)}</span>${
    favoriteMark(entry)
  }${ratingBadge(entry, schema)}</a></li>`;
}

// The app's type scale (`CuratrTextStyle`, #110), mirrored in the app's own Muli: screen title 22
// bold, section 18 bold, row title 16 bold, body 16, control 14 bold, secondary 14 grey, caption 12
// grey. A Field's name, a legend and a form's label are set as row titles. Until Muli
// arrives the system font stands in (`font-display: swap`), so text never waits on it.
const STYLE = `
@font-face { font-family: "Muli"; font-weight: 400; font-display: swap; src: url("${FONT_PATHS.regular}") format("woff2"); }
@font-face { font-family: "Muli"; font-weight: 700; font-display: swap; src: url("${FONT_PATHS.bold}") format("woff2"); }
:root { color-scheme: light; }
* { box-sizing: border-box; }
body { margin: 0; background: #F5F3ED; color: #000; font-size: 16px; line-height: 1.4; font-family: "Muli", -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }
main { max-width: 640px; margin: 0 auto; padding: 32px 16px 64px; }
h1 { font-size: 22px; margin: 0 0 8px; overflow-wrap: anywhere; }
.description { color: #666; margin: 0 0 8px; white-space: pre-line; overflow-wrap: anywhere; }
.count { color: #666; font-size: 14px; margin: 0 0 24px; }
.empty { color: #666; }
.watch { margin: 0 0 24px; }
.watch a { display: inline-block; background: #000; color: #fff; text-decoration: none; font-weight: 700; border-radius: 50px; padding: 10px 18px; margin-right: 4px; }
ol { list-style: none; margin: 0; padding: 0; }
.entry-row { display: flex; align-items: center; gap: 12px; background: #fff; border: 1px solid #000; border-radius: 21px; padding: 12px 14px; margin: 0 0 12px; color: inherit; text-decoration: none; }
.entry-row:active { background: #EFE9DE; }
.entry-name { flex: 1; min-width: 0; font-weight: 700; overflow-wrap: anywhere; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.tile { flex: none; display: flex; align-items: center; justify-content: center; background: #fff; border: 1px solid #000; border-radius: 14px; overflow: hidden; }
.tile img { width: 100%; height: 100%; object-fit: cover; }
.tile.small { width: 56px; height: 56px; }
.tile.large { width: 88px; height: 88px; }
.tile.small svg { width: 20px; height: 20px; }
.tile.large svg { width: 31px; height: 31px; }
.favorite { flex: none; color: #000; font-size: 18px; line-height: 1; margin-right: 8px; }
.rating { flex: none; display: inline-flex; align-items: center; height: 32px; background: #F7B15B; border: 1px solid #000; border-radius: 50px; padding: 0 12px; font-weight: 700; font-size: 14px; }
.rating.unrated { background: #fff; color: #666; }
.back { display: inline-block; color: #000; font-weight: 700; text-decoration: none; margin: 0 0 20px; overflow-wrap: anywhere; }
.entry-head { display: flex; align-items: center; gap: 12px; margin: 0 0 8px; }
.entry-head div { min-width: 0; display: flex; flex-direction: column; align-items: flex-start; gap: 8px; }
.entry-head h1 { margin: 0; }
.entry-title { display: flex; align-items: center; }
.place { display: inline-flex; flex-direction: column; align-items: flex-start; text-align: left; background: none; color: inherit; border: 0; border-radius: 0; padding: 0; font-weight: 400; text-decoration: underline; cursor: pointer; }
.maps-sheet { width: min(100% - 32px, 400px); margin: auto auto 16px; padding: 16px; background: #F5F3ED; border: 1px solid #000; border-radius: 25px; color: #000; }
.maps-sheet::backdrop { background: rgba(0, 0, 0, 0.3); }
.maps-sheet .label { text-align: center; }
.maps-app, .maps-cancel { display: block; width: 100%; text-align: center; font-weight: 700; border-radius: 50px; padding: 12px 22px; margin: 0 0 8px; text-decoration: none; }
.maps-app { background: #fff; color: #000; border: 1px solid #000; }
.maps-cancel { margin: 0; }
.place-title { font-weight: 700; }
.place-subtitle { color: #666; font-size: 14px; }
.tiles { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 4px; }
dl { margin: 0; }
dt, legend, .label { font-size: 16px; font-weight: 700; }
dt { margin-top: 24px; }
.fields dd + dt { margin-top: 16px; padding-top: 16px; border-top: 1px solid #D9D9D9; }
dd { margin: 4px 0 0; overflow-wrap: anywhere; white-space: pre-line; }
.owner { margin: 0 0 8px; font-weight: 700; }
.owner a { color: inherit; }
.profile-head { text-align: center; margin: 0 0 24px; }
.profile-head h1 { margin: 0; }
.handle { color: #666; margin: 4px 0 0; overflow-wrap: anywhere; }
.picture { display: flex; align-items: center; justify-content: center; width: 96px; height: 96px; margin: 0 auto 12px; background: #fff; border: 1px solid #000; border-radius: 50%; overflow: hidden; }
.picture img { width: 100%; height: 100%; object-fit: cover; }
.picture.default svg { width: 72px; height: 72px; }
.bio { margin: 12px 0 0; white-space: pre-line; overflow-wrap: anywhere; }
.cards { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
.card { display: flex; flex-direction: column; justify-content: flex-end; gap: 4px; min-height: 140px; padding: 14px; background: #fff; color: #000; border: 1px solid #000; border-radius: 25px; text-decoration: none; overflow: hidden; }
.card:active { opacity: 0.8; }
.card-icon { width: 44px; height: 44px; border: 1px solid #000; border-radius: 50%; overflow: hidden; margin-bottom: auto; }
.card-icon img { width: 100%; height: 100%; object-fit: cover; }
.card-name { font-weight: 700; font-size: 16px; overflow-wrap: anywhere; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.card-line { font-size: 12px; opacity: var(--line-opacity, 0.75); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.footer { color: #666; font-size: 14px; margin: 32px 0 0; padding-top: 16px; border-top: 1px solid #D9D9D9; }
.footer a { color: inherit; }
fieldset { border: 0; margin: 0 0 20px; padding: 0; }
legend, .label { display: block; margin: 0 0 8px; }
.choice { display: flex; align-items: center; gap: 10px; background: #fff; border: 1px solid #000; border-radius: 14px; padding: 12px 14px; margin: 0 0 8px; }
textarea, input[type=email] { width: 100%; font: inherit; background: #fff; border: 1px solid #000; border-radius: 14px; padding: 12px 14px; margin: 0 0 20px; }
textarea { min-height: 140px; resize: vertical; }
button { font: inherit; font-weight: 700; background: #000; color: #fff; border: 0; border-radius: 50px; padding: 12px 22px; }
/* Keyboard focus shows plainly on the cream background (the Report forms' accessibility check, #197). */
a:focus-visible, input:focus-visible, textarea:focus-visible, button:focus-visible { outline: 3px solid #000; outline-offset: 2px; }
.choice:focus-within { outline: 3px solid #000; outline-offset: 2px; }
.error { color: #B3261E; font-weight: 700; margin: 0 0 16px; }
.hint { color: #666; font-size: 14px; margin: -12px 0 20px; }
`;

function documentShell(title: string, body: string, extraHead = ""): string {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">${extraHead}
<title>${escapeHtml(title)}</title>
<style>${STYLE}</style>
</head>
<body>
<main>
${body}
</main>
</body>
</html>
`;
}

/** The most Entries the List page shows (#89), so it stays fast however long the List grows -- well
 * under the ~500-Entry ceiling (#7). The rest are the app's to show. */
export const MAX_ENTRIES_SHOWN = 200;

/** The Entries the List page shows: the newest `MAX_ENTRIES_SHOWN`. */
export function listPageEntries(list: SharedList): SharedListEntry[] {
  return list.entries.slice(0, MAX_ENTRIES_SHOWN);
}

function entryCount(shown: number, total: number): string {
  if (shown < total) return `The newest ${shown} of ${total} Entries`;
  return total === 1 ? "1 Entry" : `${total} Entries`;
}

export interface ShareLinkPageLinks {
  /** The List page: where an Entry page leads back to, and the base of its rows' links. */
  listPath: string;
  /** Where the List page's Watch link goes: a Universal Link the app claims, and the App Store for
   * anyone without the app. iOS keeps a tap on a link to the page's own domain in Safari, so it's
   * on the app subdomain (`ShareLinkDeps.appLinkOrigin`) once there is one; till then only the
   * banner below opens the app from these pages. */
  watchUrl: string;
  /** Where reporting the List starts; an Entry's Report adds its id. */
  reportPath: string;
  /** Safari's Smart App Banner, which opens the app at `appArgument` when it's installed and
   * offers the App Store when it isn't -- with no JavaScript. Null until Curatr is listed.
   * `appArgument` is the List's `/share/<token>`, not Watch: opening from the banner shows the
   * List with Watch a tap away, and only the Watch link Watches on open (#115). */
  appBanner: { appStoreId: string; appArgument: string } | null;
}

/** What both pages carry in their head: the banner, and a link preview that names the List and
 * nothing more -- never a Photo (#14), and nothing an unfurl would show that the page doesn't. */
function sharedHead(list: SharedList, links: ShareLinkPageLinks): string {
  const banner = links.appBanner === null ? "" : `
<meta name="apple-itunes-app" content="app-id=${
    escapeHtml(links.appBanner.appStoreId)
  }, app-argument=${escapeHtml(links.appBanner.appArgument)}">`;
  return `
<meta property="og:title" content="${escapeHtml(list.details.name)}">
<meta property="og:site_name" content="Curatr">${banner}`;
}

export function renderSharedListPage(
  list: SharedList,
  links: ShareLinkPageLinks,
  photoUrls: PhotoUrls,
): string {
  const { name, description } = list.details;
  const shown = listPageEntries(list);
  const rows = shown.map((entry) =>
    entryRow(entry, list.schema, links, photoUrls)
  );
  const count = entryCount(shown.length, list.entries.length);
  return documentShell(
    name,
    `<h1>${escapeHtml(name)}</h1>
${ownerLine(list.owner)}${
      description
        ? `<p class="description">${escapeHtml(description)}</p>\n`
        : ""
    }<p class="count">${count}</p>
<p class="watch"><a href="${
      escapeHtml(links.watchUrl)
    }">Watch in the Curatr app</a> to see this List as it changes.</p>
${
      rows.length === 0
        ? `<p class="empty">No Entries yet.</p>`
        : `<ol>\n${rows.join("\n")}\n</ol>`
    }
${footer(links.reportPath, "Report this List")}`,
    sharedHead(list, links),
  );
}

/** One Entry, as the app's read-only Entry screen shows it. */
export function renderEntryPage(
  list: SharedList,
  entry: SharedListEntry,
  links: ShareLinkPageLinks,
  photoUrls: PhotoUrls,
): string {
  const fields = list.schema.fields.map((field) =>
    `<dt>${escapeHtml(fieldLabel(field))}</dt><dd>${
      fieldValue(field, entry, photoUrls)
    }</dd>`
  );
  const place = placeItem(entry, list.schema);
  return documentShell(
    `${entry.name} · ${list.details.name}`,
    `<a class="back" href="${escapeHtml(links.listPath)}">← ${
      escapeHtml(list.details.name)
    }</a>
<div class="entry-head">${
      photoTile("large", mainPhoto(entry), photoUrls)
    }<div><span class="entry-title"><h1>${escapeHtml(entry.name)}</h1>${
      favoriteMark(entry)
    }</span>${ratingBadge(entry, list.schema)}</div></div>
${fields.length === 0 ? "" : `<dl class="fields">${fields.join("")}</dl>`}${
      place === null ? "" : `<dl>${place}</dl>`
    }
${footer(`${links.reportPath}/${entry.id}`, "Report this Entry")}`,
    sharedHead(list, links),
  );
}

/** Where to reach Curatr: on every Share Link page (#24), since someone handed a QR code has never
 * seen the App Store listing. */
export const CONTACT_EMAIL = "support@getcuratr.app";

/** A List's, an Entry's or a Profile's page foot: reporting it, and the contact address -- also
 * where a complaint or an appeal goes (OSA s.21), so it says so. */
function footer(reportPath: string, reportLabel: string): string {
  return `<footer class="footer"><a href="${escapeHtml(reportPath)}">${
    escapeHtml(reportLabel)
  }</a> · Questions, complaints or appeals? <a href="mailto:${CONTACT_EMAIL}">${CONTACT_EMAIL}</a></footer>`;
}

/** Each Report category as the form offers it, in the order it offers them. */
const REPORT_CATEGORY_LABELS: Record<ReportCategory, string> = {
  sexual_content: "Sexual content",
  violence_or_hate: "Violence or hate",
  harassment: "Harassment",
  illegal: "Something illegal",
  other: "Something else",
};

/** The most a Report's account of the problem may run to, as `submit_share_link_report` allows. */
export const MAX_REPORT_DETAILS = 5000;

export interface ReportFormPage {
  /** The List's or Entry's name, or the Profile's as visitors see it. */
  subjectName: string;
  about: "list" | "entry" | "profile";
  /** Where the form posts. */
  action: string;
  /** The page being reported, to go back to. */
  backPath: string;
  /** Proof this visitor fetched the form (form_token.ts), posted back with it. */
  formToken: string;
  /** What was chosen and typed last time, sent back when it needs fixing. */
  category: string;
  details: string;
  error: string | null;
  /** For an Entry, where its intimate image Report is made instead; null otherwise. */
  intimateImagePath: string | null;
}

/** What a Report form says it's asking about. A Profile is reported for what's on the page itself:
 * its name, Handle, picture or bio. */
function reportFormPrompt(about: ReportFormPage["about"]): string {
  if (about === "profile") {
    return "Tell us what's wrong with this Profile — its name, Handle, picture or bio. Its Account is never told who reported it, or what was said.";
  }
  return `Tell us what's wrong with this ${
    about === "list" ? "List" : "Entry"
  }. Whoever made it is never told who reported it, or what was said.`;
}

/** Reporting a List, an Entry or a Profile: a category and the reporter's account of the problem.
 * Copyright
 * isn't a category -- it leads to the designated agent instead. */
export function renderReportFormPage(page: ReportFormPage): string {
  const choices = Object.entries(REPORT_CATEGORY_LABELS).map((
    [value, label],
  ) =>
    `<label class="choice"><input type="radio" name="category" value="${value}"${
      page.category === value ? " checked" : ""
    } required> ${escapeHtml(label)}</label>`
  );
  return documentShell(
    `Report ${page.subjectName}`,
    `<a class="back" href="${escapeHtml(page.backPath)}">← Back</a>
<h1>Report ${escapeHtml(page.subjectName)}</h1>
<p class="description">${escapeHtml(reportFormPrompt(page.about))}</p>
<p class="description">Is it your own work, used without permission? <a href="/copyright">Copyright claims go to our designated agent</a> instead.</p>
${
      page.intimateImagePath === null
        ? ""
        : `<p class="description">Is it an intimate image of you, or of someone you act for, shared without consent? <a href="${
          escapeHtml(page.intimateImagePath)
        }">Report an intimate image instead</a>, and we'll hide it while we look.</p>\n`
    }${errorLine(page.error)}<form method="post" action="${escapeHtml(page.action)}">
<input type="hidden" name="form_token" value="${escapeHtml(page.formToken)}">
<fieldset><legend>What's the problem?</legend>
${choices.join("\n")}
</fieldset>
<label class="label" for="details">What happened?</label>
<textarea name="details" id="details" maxlength="${MAX_REPORT_DETAILS}" required>${
      escapeHtml(page.details)
    }</textarea>
<button type="submit">Send Report</button>
</form>`,
  );
}

/** A form's error, announced to screen readers the moment it appears. */
function errorLine(error: string | null): string {
  return error === null ? "" : `<p class="error" role="alert">${escapeHtml(error)}</p>\n`;
}

export interface IntimateImageFormPage {
  /** The Entry's name. */
  subjectName: string;
  /** Where the form posts. */
  action: string;
  /** The Entry's page, to go back to. */
  backPath: string;
  formToken: string;
  /** What was chosen and typed last time, sent back when it needs fixing. */
  subjectRole: string;
  email: string;
  details: string;
  declared: boolean;
  error: string | null;
}

/** An intimate image Report (CONTEXT.md, Report; OSA s.20A): who the reporter is to the person
 * shown, an address to reach them at, and the declarations. Everything a valid one needs and nothing
 * more -- an account of the problem is optional. */
export function renderIntimateImageFormPage(page: IntimateImageFormPage): string {
  const role = (value: string, label: string) =>
    `<label class="choice"><input type="radio" name="subject_role" value="${value}"${
      page.subjectRole === value ? " checked" : ""
    } required> ${label}</label>`;
  return documentShell(
    `Report an intimate image`,
    `<a class="back" href="${escapeHtml(page.backPath)}">← Back</a>
<h1>Report an intimate image</h1>
<p class="description">If ${
      escapeHtml(page.subjectName)
    } shows an intimate image of you, or of someone you're acting for, shared without their consent, tell us here. We normally hide it straight away, and always act within 48 hours. Whoever posted it is never told who reported it.</p>
${errorLine(page.error)}<form method="post" action="${escapeHtml(page.action)}">
<input type="hidden" name="form_token" value="${escapeHtml(page.formToken)}">
<fieldset><legend>Who is in the image?</legend>
${role("subject", "Me")}
${role("acting_for_subject", "Someone I'm acting for")}
</fieldset>
<label class="label" for="email">Your email address</label>
<p class="hint" id="email-hint">So we can tell you what we did. We use it for nothing else.</p>
<input type="email" name="email" id="email" value="${
      escapeHtml(page.email)
    }" autocomplete="email" aria-describedby="email-hint" required>
<label class="label" for="details">Anything else we should know? (Optional)</label>
<textarea name="details" id="details" maxlength="${MAX_REPORT_DETAILS}">${
      escapeHtml(page.details)
    }</textarea>
<label class="choice"><input type="checkbox" name="declared"${
      page.declared ? " checked" : ""
    } required> I confirm this is an intimate image, that I'm the person shown or acting for them, and that this report is made in good faith and is true to the best of my knowledge.</label>
<button type="submit">Send Report</button>
</form>`,
  );
}

/** Confirms an intimate image Report arrived. Its address came with it, so nothing more is asked. */
export function renderIntimateImageReceivedPage(back: ReportBackLink): string {
  return documentShell(
    "Report received",
    `<h1>We've received your report</h1>
<p class="description">Thank you. We look at intimate image reports first, and act on them within 48 hours. We'll write to you once we have. If you disagree with what we decide, reply to that email to appeal.</p>
${backFooter(back)}`,
  );
}

/** Where a Report's confirmation leads back to: the List, or the Profile. */
export interface ReportBackLink {
  path: string;
  label: string;
}

export interface ReportReceivedPage {
  /** Where the email form posts. */
  action: string;
  back: ReportBackLink;
  email: string;
  error: string | null;
}

/** Confirms the Report arrived (DSA Article 16), and asks for an address to tell the reporter what
 * was decided -- saying that's what it's for. */
export function renderReportReceivedPage(page: ReportReceivedPage): string {
  return documentShell(
    "Report received",
    `<h1>We've received your report</h1>
<p class="description">Thank you. We review every report promptly, and act on credible ones before we've finished looking into them. If you disagree with what we decide, reply to our email to appeal.</p>
${errorLine(page.error)}<form method="post" action="${escapeHtml(page.action)}">
<label class="label" for="email">Your email address</label>
<p class="hint" id="email-hint">Optional — so we can tell you what we decided. We use it for nothing else.</p>
<input type="email" name="email" id="email" value="${
      escapeHtml(page.email)
    }" autocomplete="email" aria-describedby="email-hint" required>
<button type="submit">Send</button>
</form>
${backFooter(page.back)}`,
  );
}

function backFooter(back: ReportBackLink): string {
  return `<p class="footer"><a href="${escapeHtml(back.path)}">${
    escapeHtml(back.label)
  }</a></p>`;
}

export function renderReportEmailAddedPage(
  email: string,
  back: ReportBackLink,
): string {
  return documentShell(
    "Report received",
    `<h1>Thanks</h1>
<p class="description">We'll write to ${
      escapeHtml(email)
    } once we've decided what to do about your report.</p>
${backFooter(back)}`,
  );
}

/** Where a copyright claim goes: the designated agent, as the Terms of Use (§7) publish them. */
export function renderCopyrightPage(): string {
  return documentShell(
    "Copyright claims",
    `<h1>Copyright claims</h1>
<p class="description">If you believe something on Curatr infringes your copyright, send a notice to our designated agent rather than using the report form.</p>
<dl>
<dt>Designated Agent</dt><dd>Kai Su
Joß-Fritz-Str. 2, 71034 Böblingen, Germany
<a href="mailto:${CONTACT_EMAIL}">${CONTACT_EMAIL}</a></dd>
</dl>
<p class="description">A valid notice under 17 U.S.C. § 512(c)(3) must identify the work, identify the material and where it is on Curatr, and include your contact details, a statement that you believe in good faith the use isn't authorised, a statement that the notice is accurate, and your signature.</p>`,
  );
}

/** Where the Watch link lands before Curatr has an App Store listing to send anyone to. */
export function renderNotOnAppStorePage(): string {
  return documentShell(
    "Curatr",
    `<h1>Curatr for iPhone</h1>
<p class="description">The Curatr app isn't on the App Store yet. Once it is, this link opens it.</p>`,
  );
}

export function renderNotFoundPage(): string {
  return documentShell(
    "Not found",
    `<h1>This link doesn't lead anywhere</h1>
<p class="description">It may have been mistyped, or it no longer works.</p>`,
  );
}

/** A lookup that failed, rather than a link that leads nowhere: worth retrying, and so not the
 * 404. */
export function renderErrorPage(): string {
  return documentShell(
    "Something went wrong",
    `<h1>Something went wrong</h1>
<p class="description">This page couldn't be loaded just now. Try again in a moment.</p>`,
  );
}

/** How an Account is named to visitors: its display name, else its Handle -- never anything else
 * it signed in with. */
export function profileName(profile: ProfileSummary): string {
  return profile.display_name ?? `@${profile.handle}`;
}

function profilePath(profile: ProfileSummary): string {
  return `/@${profile.handle}`;
}

/** "by <owner>" under a shared List's name, leading to the owner's Profile. */
function ownerLine(owner: ProfileSummary | null): string {
  if (owner === null) return "";
  return `<p class="owner">by <a href="${escapeHtml(profilePath(owner))}">${
    escapeHtml(profileName(owner))
  }</a></p>
`;
}

/** The List presets from before ADR-0018: each one's hex by the name Lists stored, and the new preset
 * it draws as, the closest by eye. `ListColor.oldPresets` is the app's copy. */
const OLD_PRESETS: { name: string; hex: string; drawsAs: string }[] = [
  { name: "white", hex: "#ffffff", drawsAs: "#ffffff" },
  { name: "black", hex: "#000000", drawsAs: "#000000" },
  { name: "red", hex: "#cc5c5c", drawsAs: "#ff7a70" },
  { name: "orange", hex: "#ccb05c", drawsAs: "#ffdc58" },
  { name: "yellow", hex: "#94cc5c", drawsAs: "#7edc8b" },
  { name: "green", hex: "#5ccc78", drawsAs: "#7edc8b" },
  { name: "teal", hex: "#5ccccc", drawsAs: "#5fd9d0" },
  { name: "blue", hex: "#5c78cc", drawsAs: "#74b9ff" },
  { name: "purple", hex: "#945ccc", drawsAs: "#b79cff" },
  { name: "pink", hex: "#cc5cb0", drawsAs: "#ff90e8" },
];

/** The colour a List's stored card colour draws as, or null for one that can't be read. */
function cardHex(stored: unknown): string | null {
  if (typeof stored !== "string") return null;
  const hex = stored.toLowerCase();
  const old = OLD_PRESETS.find((preset) => preset.name === stored || preset.hex === hex);
  if (old !== undefined) return old.drawsAs;
  return /^#[0-9a-f]{6}$/.test(hex) ? hex : null;
}

/** The red, green and blue of a "#rrggbb", 0 to 255. */
function channels(hex: string): number[] {
  return [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16));
}

/** WCAG's relative luminance, 0 for black to 1 for white. */
function luminance(rgb: number[]): number {
  const [red, green, blue] = rgb.map((value) => {
    const channel = value / 255;
    return channel <= 0.03928
      ? channel / 12.92
      : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

/** WCAG's contrast ratio between two relative luminances. */
function contrast(first: number, second: number): number {
  return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05);
}

/** Black or white, whichever contrasts more with `hex`, as the app's `ListColor.ink`. */
function inkOn(hex: string): string {
  const ground = luminance(channels(hex));
  return contrast(ground, 1) > contrast(ground, 0) ? "#ffffff" : "#000000";
}

/** Whether supporting text, the ink at `.card-line`'s 75%, still reads on `hex`, as the app's
 * `ListPalette.supportingInkOpacity`. */
function softInkReads(hex: string): boolean {
  const ink = channels(inkOn(hex));
  const card = channels(hex);
  const softened = card.map((value, at) =>
    Math.round(value + (ink[at] - value) * 0.75)
  );
  return contrast(luminance(softened), luminance(card)) >= 4.5;
}

type CardIcon = {
  /** The photo icon's object, if the image is a photo. */
  photoId: string | null;
  /** The card's colour -- `background_color`, when it reads -- and the ink on it. */
  colors: { foreground: string; background: string } | null;
};

/** What a List's icon gives its card: its colours, whatever its kind, and a photo to show. A
 * symbol's glyph is an SF Symbol, which no web page can draw, so a symbol gives only its colours
 * -- the card's background and its text's, as the app's `ListCard` colours itself. */
function cardIcon(icon: unknown): CardIcon | null {
  if (typeof icon !== "object" || icon === null) return null;
  const { kind, background_color, photo_id } = icon as Record<
    string,
    unknown
  >;
  const background = cardHex(background_color);
  return {
    photoId: kind === "photo" && typeof photo_id === "string" ? photo_id : null,
    colors: background ? { foreground: inkOn(background), background } : null,
  };
}

/** The Photos a Profile page shows, to sign: its picture, and its cards' photo icons. */
export function profilePhotoIds(profile: Profile): string[] {
  const icons = profile.lists.flatMap((list) => {
    const photoId = cardIcon(list.details.icon)?.photoId;
    return photoId ? [photoId] : [];
  });
  return profile.picture_photo_id === null
    ? icons
    : [profile.picture_photo_id, ...icons];
}

/** The profile picture, or -- with none set, or none that signed -- the default icon: the app's
 * `person.crop.circle`, a head and shoulders in a circle. */
function profilePicture(profile: Profile, photoUrls: PhotoUrls): string {
  const url = profile.picture_photo_id === null
    ? undefined
    : photoUrls[profile.picture_photo_id];
  if (url) {
    return `<span class="picture"><img src="${escapeHtml(url)}" alt=""></span>`;
  }
  return `<span class="picture default" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="#666" stroke-width="1.4" stroke-linecap="round"><circle cx="12" cy="9.5" r="3.5"/><path d="M5.6 18.4a7.5 7.5 0 0 1 12.8 0"/></svg></span>`;
}

/** One List on a Profile, as the app's `ListCard`: its icon, name and a line of description, and
 * for a List the Account doesn't own, whose it is. It opens the List's Share Link page. */
function profileCard(list: ProfileList, photoUrls: PhotoUrls): string {
  const icon = cardIcon(list.details.icon);
  const style = icon?.colors
    ? ` style="background:${icon.colors.background};color:${icon.colors.foreground}${
      softInkReads(icon.colors.background) ? "" : ";--line-opacity:1"
    }"`
    : "";
  const photoUrl = icon?.photoId ? photoUrls[icon.photoId] : undefined;
  const iconHtml = photoUrl
    ? `<span class="card-icon"><img src="${
      escapeHtml(photoUrl)
    }" alt=""></span>`
    : "";
  const description = list.details.description?.trim();
  const lines = [
    description
      ? `<span class="card-line">${escapeHtml(description)}</span>`
      : "",
    list.owner
      ? `<span class="card-line">with @${escapeHtml(list.owner.handle)}</span>`
      : "",
  ].join("");
  return `<li><a class="card" href="${
    escapeHtml(`/share/${list.share_token}`)
  }"${style}>${iconHtml}<span class="card-name">${
    escapeHtml(list.details.name)
  }</span>${lines}</a></li>`;
}

/** An Account's Profile: its picture, name, Handle and bio, then its Public Lists as the app's
 * two-column grid of cards. */
export function renderProfilePage(
  profile: Profile,
  photoUrls: PhotoUrls,
): string {
  const name = profileName(profile);
  const handleLine = profile.display_name === null
    ? ""
    : `\n<p class="handle">@${escapeHtml(profile.handle)}</p>`;
  const bio = profile.bio === null
    ? ""
    : `\n<p class="bio">${escapeHtml(profile.bio)}</p>`;
  const cards = profile.lists.map((list) => profileCard(list, photoUrls));
  return documentShell(
    name,
    `<header class="profile-head">
${profilePicture(profile, photoUrls)}
<h1>${escapeHtml(name)}</h1>${handleLine}${bio}
</header>
${
      cards.length === 0
        ? `<p class="empty">No Public Lists yet.</p>`
        : `<ul class="cards">\n${cards.join("\n")}\n</ul>`
    }
${footer(`/report/@${profile.handle}`, "Report this Profile")}`,
    `
<meta property="og:title" content="${escapeHtml(name)}">
<meta property="og:site_name" content="Curatr">`,
  );
}
