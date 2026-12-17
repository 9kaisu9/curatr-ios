// Validates `{description, symbols}` before any limit check or model call, so a malformed request
// never spends one of the day's proposals.
import type { ProposalArgs } from "./types.ts";

/** Far more than anyone says or types to describe a List; a ceiling on what reaches the model. */
export const INPUT_DESCRIPTION_LIMIT = 2000;

export type ParsedProposeRequest =
  | { ok: true; value: ProposalArgs }
  | { ok: false; message: string };

export function parseProposeRequestBody(body: unknown): ParsedProposeRequest {
  if (typeof body !== "object" || body === null) {
    return { ok: false, message: "request body must be a JSON object" };
  }
  const { description, symbols } = body as Record<string, unknown>;

  if (typeof description !== "string" || description.trim().length === 0) {
    return { ok: false, message: "description must be a non-empty string" };
  }
  if ([...description].length > INPUT_DESCRIPTION_LIMIT) {
    return {
      ok: false,
      message:
        `description must be at most ${INPUT_DESCRIPTION_LIMIT} characters`,
    };
  }
  if (
    !Array.isArray(symbols) || symbols.length === 0 ||
    !symbols.every((symbol) => typeof symbol === "string" && symbol.length > 0)
  ) {
    return {
      ok: false,
      message: "symbols must be a non-empty array of strings",
    };
  }

  return { ok: true, value: { description: description.trim(), symbols } };
}
