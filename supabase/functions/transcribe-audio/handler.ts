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
  /** How many Voice Entries this Account has left, from `voice_entry_allowance` -- the Trial
   * Grant's remainder, or this month's if it's subscribed (#92). */
  getRemainingVoiceEntries(accountId: string): Promise<number>;
  /** How many List Proposals this Account has left today (#245) -- what gates a List's spoken
   * description instead of the Voice Entry allowance. Read-only: propose-list counts them. */
  getListProposalsLeft(accountId: string): Promise<{ remaining: number; limit: number }>;
  /** Counts a transcribed List description as one of the day's List Proposals: transcribing costs
   * too. The proposal made from it then counts no second time (`record_list_proposal_usage`). */
  recordListProposalTranscription(accountId: string): Promise<void>;
  callTranscription(
    args: { audioBytes: Uint8Array; mimeType: string },
  ): Promise<TranscriptionResult>;
  /** Stores one transcript against the Account that authored it, per #5's "the transcript is kept
   * server-side until Account Deletion". May throw -- the handler treats a failure here as
   * non-fatal (see `handleTranscribeRequest`). */
  saveTranscript(accountId: string, transcript: string): Promise<void>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/**
 * Stores a successful transcript, and only a successful one -- a refused request (no Account, no
 * allowance, malformed body) and a failed transcription never reach here, so neither leaves
 * anything behind for Account Deletion to erase.
 *
 * Two deliberate choices:
 *
 * - A transcript with no actual speech in it (AssemblyAI answers "completed" with empty text for
 *   silence) is dropped rather than stored. It is still returned to the caller, which shows the
 *   user an empty transcript and lets them retry; there is nothing in it worth keeping, and
 *   nothing a user would expect Account Deletion to have to erase.
 * - A storage failure does not fail the request. The user's Voice Entry is mid-flight and the
 *   transcript is already in hand; turning a good transcription into an error would cost them the
 *   recording (which is never retained) and, in the extraction step that follows, an allowance.
 *   The failure is logged for the function's own logs instead. This is deliberately the opposite
 *   of how `extract-entry` treats its own service_role write: a failed `recordUsage` there does
 *   fail the request, because a silently-undercounted allowance is a billing problem, whereas a
 *   lost transcript costs a user nothing they can see.
 */
async function persistTranscript(
  saveTranscript: TranscribeDeps["saveTranscript"],
  accountId: string,
  transcript: string,
): Promise<void> {
  if (transcript.trim().length === 0) return;
  try {
    await saveTranscript(accountId, transcript);
  } catch (error) {
    console.error("failed to persist Voice Entry transcript", error);
  }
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

  const forListProposal = parsed.purpose === "list_proposal";
  if (forListProposal) {
    // Free, but no more often than propose-list would answer: a List's description that can't be
    // proposed today isn't worth transcribing.
    const { remaining, limit } = await deps.getListProposalsLeft(accountId);
    if (remaining <= 0) {
      return jsonResponse(429, { error: "daily_limit_reached", limit });
    }
  } else if (await deps.getRemainingVoiceEntries(accountId) <= 0) {
    return jsonResponse(402, { error: "quota_exhausted" });
  }

  const result = await deps.callTranscription(parsed.value);

  switch (result.outcome) {
    case "success":
      // A List's description is never kept (#245), unlike a Voice Entry's transcript; only that
      // one was transcribed is counted.
      if (forListProposal) {
        await deps.recordListProposalTranscription(accountId);
      } else {
        await persistTranscript(deps.saveTranscript, accountId, result.transcript);
      }
      return jsonResponse(200, { transcript: result.transcript });
    case "error":
      return jsonResponse(502, {
        error: "transcription_failed",
        message: result.message,
      });
  }
}
