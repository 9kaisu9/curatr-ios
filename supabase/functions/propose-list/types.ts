// Shared shapes for the propose-list Edge Function (#245).

/** What one proposal call needs: the user's description, spoken or typed, and the fixed icon set
 * the app offers, so the model can only pick from what Create List can show. Neither is stored. */
export interface ProposalArgs {
  description: string;
  symbols: string[];
}

/** One model call's outcome, independent of the Anthropic SDK. `answer` is the parsed JSON, not
 * yet checked -- `sanitizeProposal` does that. */
export type ProposalResult =
  | { outcome: "success"; answer: unknown }
  | { outcome: "refused" }
  | { outcome: "error"; message: string };
