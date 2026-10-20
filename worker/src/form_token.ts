// A Report form's proof it was fetched (#113): an HMAC, under a secret only the Worker holds, over
// what the form reports, the visitor's IP and when it was served. A Report is sent on only with a
// token for the same subject and IP, at most a day old -- so a bot can't report a Share Link or a
// Profile without first fetching its form, from the address it then reports from. The token never
// leaves the Worker's own form-and-post round trip, so nothing else needs to check it.
//
// Web Crypto only, so the same code runs in the Workers runtime and under `deno test`.

/** How long a fetched form stays good for: a day, ample for anyone filling it in. */
export const FORM_TOKEN_LIFETIME_SECONDS = 24 * 60 * 60;

/** How far ahead of the Worker's clock an issue time may be: a token is minted and checked by the
 * same Worker, but not always the same machine. */
const CLOCK_SKEW_SECONDS = 60;

/** `<issued at, Unix seconds>.<HMAC-SHA256, base64url>`. */
const TOKEN_PATTERN = /^(\d{1,12})\.([A-Za-z0-9_-]{43})$/;

async function hmacKey(secret: string): Promise<CryptoKey> {
  return await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );
}

/** What's signed. Newline-separated, since none of a subject, an IP or a number holds one. */
function message(
  subject: string,
  ip: string,
  issuedAt: number,
): Uint8Array<ArrayBuffer> {
  return new TextEncoder().encode(
    `curatr-report-form\n${subject}\n${ip}\n${issuedAt}`,
  );
}

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function fromBase64url(text: string): Uint8Array<ArrayBuffer> {
  const binary = atob(text.replaceAll("-", "+").replaceAll("_", "/"));
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

/** A token for the form about `subject`, served to `ip` at `now`. With no secret, none at all: Web
 * Crypto won't key an HMAC with nothing, and nothing would verify it anyway. */
export async function mintFormToken(
  secret: string,
  subject: string,
  ip: string,
  now: Date,
): Promise<string> {
  if (secret === "") return "";
  const issuedAt = Math.floor(now.getTime() / 1000);
  const mac = await crypto.subtle.sign(
    "HMAC",
    await hmacKey(secret),
    message(subject, ip, issuedAt),
  );
  return `${issuedAt}.${base64url(new Uint8Array(mac))}`;
}

/** Whether `token` was minted under `secret` for `subject` and `ip`, at most a day before `now`.
 * An empty secret verifies nothing, so a Worker deployed without one drops every Report rather
 * than accepting forged ones. */
export async function formTokenIsValid(
  secret: string,
  token: string,
  subject: string,
  ip: string,
  now: Date,
): Promise<boolean> {
  if (secret === "") return false;
  const match = TOKEN_PATTERN.exec(token);
  if (match === null) return false;
  const issuedAt = Number(match[1]);
  const age = Math.floor(now.getTime() / 1000) - issuedAt;
  if (age > FORM_TOKEN_LIFETIME_SECONDS || age < -CLOCK_SKEW_SECONDS) {
    return false;
  }
  return await crypto.subtle.verify(
    "HMAC",
    await hmacKey(secret),
    fromBase64url(match[2]),
    message(subject, ip, issuedAt),
  );
}
