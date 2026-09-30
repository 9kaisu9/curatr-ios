// The one real call to Claude Haiku 4.5, per #18/#67. Deliberately thin and untested by unit
// tests (it's a live network call) -- `schema.ts` carries every piece of logic worth testing in
// isolation (schema construction, response parsing); this file only wires them to the SDK.
import Anthropic from "npm:@anthropic-ai/sdk@0.128.0";
import {
  buildExtractionJsonSchema,
  buildSchemaDescription,
  EXTRACTION_SYSTEM_INSTRUCTIONS,
  parseExtractionText,
} from "./schema.ts";
import type { ExtractionResult, ListSchema } from "./types.ts";

const MODEL = "claude-haiku-4-5";

/** Structured-output JSON is small and bounded by the Schema's own Field count; this is ample
 * headroom without inviting a slow, expensive runaway response. */
const MAX_TOKENS = 4096;

export function makeCallExtraction(
  client: Anthropic,
): (
  args: { transcript: string; schema: ListSchema; currentDate: string },
) => Promise<ExtractionResult> {
  return async ({ transcript, schema, currentDate }) => {
    const { jsonSchema, fieldIds } = buildExtractionJsonSchema(schema);

    let response;
    try {
      response = await client.messages.create({
        model: MODEL,
        max_tokens: MAX_TOKENS,
        // No `thinking` block: Haiku 4.5 only reasons if explicitly enabled, and this call has
        // nothing that benefits from it -- per #18, omitting it entirely is the zero-overhead path.
        // Two cache_control breakpoints, per #18: the frozen instructions, then the
        // Schema-derived prefix (byte-identical for every Voice Entry against this same List;
        // default 5-minute TTL -- the 1-hour option wasn't judged worth its 2x write premium).
        // Known limitation: Claude Haiku 4.5's minimum cacheable prefix is 4096 tokens (vs.
        // 512-2048 on newer models) -- a List with only a few short Fields combined with the
        // instructions below may land under that floor and simply not cache
        // (`cache_read_input_tokens: 0`, no error, no functional difference). Caching is
        // configured correctly regardless; it just won't always fire for a small List, and #7's
        // margin math doesn't depend on it (see #18's own per-Entry cost figure).
        system: [
          {
            type: "text",
            text: EXTRACTION_SYSTEM_INSTRUCTIONS,
            cache_control: { type: "ephemeral" },
          },
          {
            type: "text",
            text: buildSchemaDescription(schema),
            cache_control: { type: "ephemeral" },
          },
        ],
        output_config: {
          format: { type: "json_schema", schema: jsonSchema },
        },
        // `currentDate` varies every day, so it can't live in either cached system block above --
        // it goes in the per-call user message instead, labeled separately from the transcript so
        // the model doesn't mistake it for something the speaker said (e.g. as the Entry's Name).
        messages: [{
          role: "user",
          content: `Reference date (today): ${currentDate}\n\nTranscript: ${transcript}`,
        }],
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return { outcome: "error", message };
    }

    if (response.stop_reason === "refusal") {
      return { outcome: "refused" };
    }

    const textBlock = response.content.find(
      (block): block is Anthropic.TextBlock => block.type === "text",
    );
    if (!textBlock) {
      return {
        outcome: "error",
        message: "extraction response carried no text block",
      };
    }

    try {
      const proposal = parseExtractionText(textBlock.text, fieldIds);
      return { outcome: "success", ...proposal };
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return { outcome: "error", message };
    }
  };
}
