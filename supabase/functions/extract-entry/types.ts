// Shared shapes for the extraction Edge Function (#67). `FieldType` matches the Postgres
// `field_type` enum (supabase/migrations/20260917162222_entry_and_field_value_tables.sql)
// verbatim, so a client can pass a List's Schema straight through with no reshaping.
export type FieldType =
  | "text"
  | "number"
  | "date"
  | "boolean"
  | "single_select"
  | "multi_select"
  | "photo";

export interface FieldSchema {
  id: string;
  name: string;
  type: FieldType;
  /** Live Option names, in picker order. Present (possibly empty) only for select types. */
  options?: string[];
}

export interface ListSchema {
  fields: FieldSchema[];
}

/** A successfully parsed and schema-validated extraction proposal. */
export interface ExtractionProposal {
  name: string | null;
  /** Keyed by `FieldSchema.id`, one entry per non-Photo Field in the List's Schema. */
  fieldValues: Record<string, unknown>;
}

/**
 * The outcome of one extraction attempt, independent of how it was produced -- the boundary
 * `handler.ts` is written against, so it never needs to know about the Anthropic SDK's own
 * response shapes. `refused` and `error` both leave the Voice Entry allowance undecremented,
 * per #67's acceptance criteria; they're kept distinct only because a refusal (the model declined
 * on safety grounds) and a transport/schema failure are different things to log.
 */
export type ExtractionResult =
  | ({ outcome: "success" } & ExtractionProposal)
  | { outcome: "refused" }
  | { outcome: "error"; message: string };
