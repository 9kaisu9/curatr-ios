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
  /** Whether this List's Entries carry a Rating at all -- independent of `fields`, since Rating is
   * a fixed per-Entry attribute every List either has or doesn't, never a user-defined Field. */
  ratingEnabled: boolean;
  /** Whether this List's Entries carry a Place (CONTEXT.md, Place) -- like Rating, part of every
   * Entry rather than a Field (ADR-0010). Only then is the model asked for a place phrase. */
  placesEnabled: boolean;
}

/** One value an earlier recording (or the user) already put on the Entry, as the app shows it --
 * e.g. `{name: "Cuisine", value: "Italian"}`. Context for a follow-up recording only: the model is
 * told to leave these null unless the new transcript changes them. */
export interface FilledValue {
  name: string;
  value: string;
}

/** How this List's Text Fields are worded (CONTEXT.md, Writing Style) -- matches the Postgres
 * `writing_style` enum verbatim. It never changes a value with a right answer. */
export type WritingStyle = "just_the_facts" | "written_up";

/** Everything one extraction call needs beyond the Schema-derived system prompt. */
export interface ExtractionArgs {
  transcript: string;
  schema: ListSchema;
  currentDate: string;
  alreadyFilled: FilledValue[];
  writingStyle: WritingStyle;
}

/** A successfully parsed and schema-validated extraction proposal. */
export interface ExtractionProposal {
  name: string | null;
  /** `null` whenever the transcript didn't state one, or whenever `ListSchema.ratingEnabled` was
   * false (the model was never asked, so there's nothing to carry through). On Curatr's own 0-10
   * scale, per `RatingFieldControl`. */
  rating: number | null;
  /** Where the transcript says the Entry happened, as spoken ("Padella in Borough") -- a phrase for
   * the app to look up, never a resolved Place. `null` whenever none was stated, or whenever
   * `ListSchema.placesEnabled` was false (the model was never asked). */
  place: string | null;
  /** Whether the speaker explicitly called the Entry a favourite (#192). Asked of every List, since
   * every List has Favorites; `false` whenever they didn't say so. */
  favorite: boolean;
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
