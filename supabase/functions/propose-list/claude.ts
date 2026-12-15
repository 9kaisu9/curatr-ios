// The one real call to Claude for a List Proposal (#245): the same model and structured-output
// approach as extract-entry/claude.ts. Thin and untested by unit tests (a live network call);
// proposal.ts holds the logic worth testing.
import Anthropic from "npm:@anthropic-ai/sdk@0.128.0";
import {
  buildProposalJsonSchema,
  PROPOSAL_SYSTEM_INSTRUCTIONS,
} from "./proposal.ts";
import type { ProposalArgs, ProposalResult } from "./types.ts";

const MODEL = "claude-haiku-4-5";

/** A proposal is at most 8 Fields with a few Options each; ample, without inviting a runaway. */
const MAX_TOKENS = 2048;

export function makeCallProposal(
  client: Anthropic,
): (args: ProposalArgs) => Promise<ProposalResult> {
  return async ({ description, symbols }) => {
    let response;
    try {
      response = await client.messages.create({
        model: MODEL,
        max_tokens: MAX_TOKENS,
        system: [{
          type: "text",
          text: PROPOSAL_SYSTEM_INSTRUCTIONS,
          cache_control: { type: "ephemeral" },
        }],
        output_config: {
          format: {
            type: "json_schema",
            schema: buildProposalJsonSchema(symbols),
          },
        },
        messages: [{ role: "user", content: description }],
      });
    } catch (error) {
      return {
        outcome: "error",
        message: error instanceof Error ? error.message : String(error),
      };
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
        message: "proposal response carried no text block",
      };
    }
    try {
      return { outcome: "success", answer: JSON.parse(textBlock.text) };
    } catch (error) {
      return {
        outcome: "error",
        message: error instanceof Error ? error.message : String(error),
      };
    }
  };
}
