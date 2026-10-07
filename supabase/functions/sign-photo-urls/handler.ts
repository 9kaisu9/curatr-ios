// The unauthenticated Photo signed-URL endpoint (#23, #86): given Photo ids, mints short-lived
// signed URLs for the ones a visitor with no Account may see -- a live Photo, in a live Entry, in a
// Public List, or a Public List's photo icon (#105), which shares the bucket. For the Share Link
// page, which has no caller wired to it yet; built now so that page doesn't have to redo Photo
// access later.
//
// Independent of Deno.serve and supabase-js: the lookup and the signing are `deps` functions, so
// the request lifecycle is testable with fakes and no network, mirroring transcribe-audio and
// extract-entry. `index.ts` wires the real implementations in.

/** How long a minted URL works. Short, because a URL handed to an anonymous browser can't be
 * revoked: making a List Private stops new URLs at once, and this bounds how long an old one
 * outlives that. The in-app viewer's own URLs (~1hr) are minted per Account, under RLS, instead. */
export const SIGNED_URL_TTL_SECONDS = 15 * 60;

/** More than one page can show: ~200 Entries, each with a Main Photo, plus Photo Fields. A bound
 * so one request can't ask Postgres and Storage about an unbounded list. */
export const MAX_PHOTO_IDS = 1000;

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface SignPhotoUrlsDeps {
  /** Which of `photoIds` are live Photos in live Entries of Public Lists, or Public Lists' photo
   * icons (`public_photo_ids`). */
  publicPhotoIds(photoIds: string[]): Promise<string[]>;
  /** A signed URL per Photo id, valid for `expiresIn` seconds. Ids Storage couldn't sign (no bytes
   * uploaded yet, say) are left out. */
  createSignedUrls(
    photoIds: string[],
    expiresIn: number,
  ): Promise<Record<string, string>>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

function parsePhotoIds(body: unknown): string[] | string {
  if (typeof body !== "object" || body === null) {
    return "body must be an object";
  }
  const { photo_ids } = body as Record<string, unknown>;
  if (!Array.isArray(photo_ids)) return "photo_ids must be an array";
  if (photo_ids.length > MAX_PHOTO_IDS) {
    return `photo_ids holds at most ${MAX_PHOTO_IDS} ids`;
  }
  if (
    !photo_ids.every((id) => typeof id === "string" && UUID_PATTERN.test(id))
  ) {
    return "photo_ids must hold only uuids";
  }
  // Lowercased because they name Storage objects, which are case-sensitive, and Postgres renders
  // a uuid lowercase.
  return [...new Set(photo_ids.map((id: string) => id.toLowerCase()))];
}

/**
 * Handles one `POST /sign-photo-urls` with `{"photo_ids": [...]}`, answering
 * `{"urls": {"<photo id>": "<signed url>"}}`. A Photo that isn't public is simply absent from the
 * answer, exactly as one that doesn't exist is -- the response never says which, so it can't be
 * used to probe for Private Lists' Photos. Needs no Authorization: the whole point is a visitor
 * with no Account.
 */
export async function handleSignPhotoUrlsRequest(
  req: Request,
  deps: SignPhotoUrlsDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return jsonResponse(400, {
      error: "invalid_request",
      message: "body must be valid JSON",
    });
  }

  const photoIds = parsePhotoIds(body);
  if (typeof photoIds === "string") {
    return jsonResponse(400, { error: "invalid_request", message: photoIds });
  }

  try {
    const allowed = photoIds.length === 0
      ? []
      : await deps.publicPhotoIds(photoIds);
    const urls = allowed.length === 0
      ? {}
      : await deps.createSignedUrls(allowed, SIGNED_URL_TTL_SECONDS);
    return jsonResponse(200, { urls });
  } catch (error) {
    console.error("failed to sign Photo URLs", error);
    return jsonResponse(500, { error: "signing_failed" });
  }
}
