// The transcription Edge Function's request handling, independent of Deno.serve and AssemblyAI --
// every effect (auth, quota, the transcription call itself) is a `deps` function, so the whole
// request lifecycle is testable with fakes and no network call. `index.ts` wires the real
// implementations in, mirroring extract-entry/handler.ts's own shape.
import { parseTranscribeRequestBody } from "./request.ts";
import type { TranscriptionResult } from "./types.ts";

export interface TranscribeDeps {
  /** Resolves the calling Account's id from the request's Authorization header, or `null` if it's
   * missing/invalid. Never throws. */
  getAccountId(authHeader: string | null): Promise<string | null>;
  /** The Trial Grant ceiling from `app_config.voice_entry_trial_grant`. */
  getTrialGrant(): Promise<number>;
  /** How many Voice Entries this Account has ever successfully extracted. */
  countUsage(accountId: string): Promise<number>;
  callTranscription(
    args: { audioBytes: Uint8Array; mimeType: string },
  ): Promise<TranscriptionResult>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/**
 * Handles one `POST /transcribe-audio` request end to end. Gated by the same Voice Entry
 * allowance `extract-entry` charges -- an Account with none left can't complete a Voice Entry
 * regardless of what transcription produces, so there's no reason to spend a transcription call on
 * it. This check is read-only here: usage is recorded once, by `extract-entry`, on a successful
 * extraction -- never here, so a transcript a user never turns into an Entry costs nothing against
 * their allowance, the same way a failed extraction call already doesn't decrement it either.
 */
export async function handleTranscribeRequest(
  req: Request,
  deps: TranscribeDeps,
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

  const parsed = parseTranscribeRequestBody(body);
  if (!parsed.ok) {
    return jsonResponse(400, {
      error: "invalid_request",
      message: parsed.message,
    });
  }

  const [trialGrant, usageCount] = await Promise.all([
    deps.getTrialGrant(),
    deps.countUsage(accountId),
  ]);
  if (usageCount >= trialGrant) {
    return jsonResponse(402, { error: "quota_exhausted" });
  }

  const result = await deps.callTranscription(parsed.value);

  switch (result.outcome) {
    case "success":
      return jsonResponse(200, { transcript: result.transcript });
    case "error":
      return jsonResponse(502, {
        error: "transcription_failed",
        message: result.message,
      });
  }
}
