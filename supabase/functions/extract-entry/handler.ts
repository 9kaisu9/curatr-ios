// The extraction Edge Function's request handling, independent of Deno.serve, the Anthropic SDK,
// and supabase-js -- every effect (auth, quota, the model call itself) is a `deps` function, so
// the whole request lifecycle (auth -> validate -> quota check -> extract -> record usage) is
// testable with fakes and no network call. `index.ts` wires the real implementations in.
import { parseExtractRequestBody } from "./request.ts";
import type { ExtractionResult, ListSchema } from "./types.ts";

export interface ExtractDeps {
  /** Resolves the calling Account's id from the request's Authorization header, or `null` if it's
   * missing/invalid. Never throws. */
  getAccountId(authHeader: string | null): Promise<string | null>;
  /** The Trial Grant ceiling from `app_config.voice_entry_trial_grant`. */
  getTrialGrant(): Promise<number>;
  /** How many Voice Entries this Account has ever successfully extracted. */
  countUsage(accountId: string): Promise<number>;
  /** Records one successful extraction against the ledger. Called only on `outcome: "success"`. */
  recordUsage(accountId: string): Promise<void>;
  callExtraction(
    args: { transcript: string; schema: ListSchema; currentDate: string },
  ): Promise<ExtractionResult>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/** Handles one `POST /extract-entry` request end to end. Every rejection path -- bad auth, a
 * malformed body, an exhausted allowance -- returns before `deps.callExtraction` is ever invoked,
 * so no request that can't succeed ever reaches (or is billed by) the model. */
export async function handleExtractRequest(
  req: Request,
  deps: ExtractDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  const accountId = await deps.getAccountId(req.headers.get("Authorization"));
  if (accountId === null) {
    return jsonResponse(401, { error: "unauthorized" });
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

  const parsed = parseExtractRequestBody(body);
  if (!parsed.ok) {
    return jsonResponse(400, {
      error: "invalid_request",
      message: parsed.message,
    });
  }

  // Read-then-later-write, not a single atomic transaction: two concurrent requests from the
  // same Account both arriving right at the ceiling could both pass this check and both later
  // record, over-granting by one. Accepted deliberately, matching #7's own framing of an
  // equivalent race ("two devices may both believe one remains... rare, correct, survivable") --
  // the Trial Grant is a one-time ~20-count safety net, not a billing-accurate ledger, so a rare
  // off-by-one here isn't worth the added complexity of a reserve-and-compensate write path.
  const [trialGrant, usageCount] = await Promise.all([
    deps.getTrialGrant(),
    deps.countUsage(accountId),
  ]);
  if (usageCount >= trialGrant) {
    return jsonResponse(402, { error: "quota_exhausted" });
  }

  const result = await deps.callExtraction({
    transcript: parsed.value.transcript,
    schema: parsed.value.schema,
    currentDate: parsed.value.currentDate,
  });

  switch (result.outcome) {
    case "success": {
      // Decrement only on success, per #67's acceptance criteria -- never for a refusal or error.
      await deps.recordUsage(accountId);
      return jsonResponse(200, {
        name: result.name,
        rating: result.rating,
        field_values: result.fieldValues,
      });
    }
    case "refused":
      return jsonResponse(502, { error: "extraction_refused" });
    case "error":
      return jsonResponse(502, {
        error: "extraction_failed",
        message: result.message,
      });
  }
}
