// propose-list's request handling, independent of Deno.serve, the Anthropic SDK and supabase-js:
// every effect is a `deps` function, so auth -> validate -> daily limit -> propose -> count is
// testable with fakes. `index.ts` wires the real ones in.
//
// Nothing here stores the description, nor the transcript it may have come from (#245): it lives
// only in this request and the model call.
import { parseProposeRequestBody } from "./request.ts";
import { type ListProposal, sanitizeProposal } from "./proposal.ts";
import type { ProposalArgs, ProposalResult } from "./types.ts";

export interface ProposeDeps {
  /** The calling Account's id from its Authorization header, or `null`. Never throws. */
  getAccountId(authHeader: string | null): Promise<string | null>;
  /** How many proposals this Account has left today, and the limit from `app_config`. */
  getProposalsLeft(
    accountId: string,
  ): Promise<{ remaining: number; limit: number }>;
  /** Counts one proposal against today. Stores who and when, never what was described. */
  recordUsage(accountId: string): Promise<void>;
  callProposal(args: ProposalArgs): Promise<ProposalResult>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/** A proposal as the app reads it: every key always present, so a Field's missing Options or
 * bounds are an explicit empty array or null. */
function proposalBody(proposal: ListProposal): Record<string, unknown> {
  return {
    name: proposal.name,
    symbol: proposal.symbol,
    description: proposal.description,
    rating_enabled: proposal.ratingEnabled,
    places_enabled: proposal.placesEnabled,
    fields: proposal.fields.map((field) => ({
      name: field.name,
      type: field.type,
      options: field.options ?? [],
      lower_bound: field.lowerBound ?? null,
      upper_bound: field.upperBound ?? null,
    })),
  };
}

export async function handleProposeRequest(
  req: Request,
  deps: ProposeDeps,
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
  const parsed = parseProposeRequestBody(body);
  if (!parsed.ok) {
    return jsonResponse(400, {
      error: "invalid_request",
      message: parsed.message,
    });
  }

  // Read-then-write, like extract-entry's allowance: two simultaneous requests at the limit could
  // both pass. The limit bounds cost; an occasional eleventh is survivable.
  const { remaining, limit } = await deps.getProposalsLeft(accountId);
  if (remaining <= 0) {
    return jsonResponse(429, { error: "daily_limit_reached", limit });
  }

  const result = await deps.callProposal(parsed.value);
  // Every answer the model gives counts, usable or not: the limit bounds what the model costs, and
  // an answer with nothing usable cost as much as one with everything.
  if (result.outcome !== "error") {
    await deps.recordUsage(accountId);
  }

  switch (result.outcome) {
    case "success": {
      const proposal = sanitizeProposal(result.answer, parsed.value.symbols);
      if (proposal === null) {
        return jsonResponse(422, { error: "nothing_usable" });
      }
      return jsonResponse(200, proposalBody(proposal));
    }
    case "refused":
      return jsonResponse(502, { error: "proposal_refused" });
    case "error":
      return jsonResponse(502, {
        error: "proposal_failed",
        message: result.message,
      });
  }
}
