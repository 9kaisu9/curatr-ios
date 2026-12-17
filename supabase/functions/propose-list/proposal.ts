// A List Proposal (CONTEXT.md): what the model suggests from a description, checked here against
// what Create List accepts before it reaches the app (#245). Structured output fixes the answer's
// *shape*; it can't enforce numeric limits, a Select's Options, or a Field count, so those are
// checked by hand -- dropping each invalid part on its own rather than the whole proposal.
// Kept apart from claude.ts so building the request and checking the answer need no network.

/** The Field Types a proposal may use -- the Postgres `field_type` enum verbatim, as in
 * extract-entry/types.ts. */
export const FIELD_TYPES = [
  "text",
  "number",
  "date",
  "boolean",
  "single_select",
  "multi_select",
  "photo",
] as const;
export type FieldType = typeof FIELD_TYPES[number];

/** At most this many Fields in a proposal (#245). */
export const MAX_FIELDS = 8;
/** Create List's own Name limit (`ListDetails.nameLimit`). */
export const NAME_LIMIT = 40;
/** Generous for a List's description, a ceiling against a runaway answer. */
const LIST_DESCRIPTION_LIMIT = 500;
/** No Select needs more than this to start with; the owner can add more. */
const MAX_OPTIONS = 12;

export interface ProposedField {
  name: string;
  type: FieldType;
  /** Present, non-empty, only for a Select. */
  options?: string[];
  /** Present only for a Number, and only when it fits: lower never above upper. */
  lowerBound?: number;
  upperBound?: number;
}

export interface ListProposal {
  /** May be empty when the model gave none but proposed Fields. */
  name: string;
  /** A symbol from the fixed set the app sent, or `null` -- never a photo. */
  symbol: string | null;
  description: string;
  ratingEnabled: boolean;
  placesEnabled: boolean;
  fields: ProposedField[];
}

function isSelect(type: FieldType): boolean {
  return type === "single_select" || type === "multi_select";
}

function trimmed(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** Cut back a whole character at a time, as `ListDetails.capped(name:)` does. */
function capped(value: string, limit: number): string {
  return [...value].slice(0, limit).join("");
}

function finite(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value)
    ? value
    : undefined;
}

function sanitizeField(value: unknown): ProposedField | null {
  if (typeof value !== "object" || value === null) return null;
  const raw = value as Record<string, unknown>;
  const name = trimmed(raw.name);
  if (name.length === 0) return null;
  if (!FIELD_TYPES.includes(raw.type as FieldType)) return null;
  const type = raw.type as FieldType;
  const field: ProposedField = { name, type };

  if (isSelect(type)) {
    const options = Array.isArray(raw.options)
      ? [...new Set(raw.options.map(trimmed).filter((o) => o.length > 0))]
      : [];
    if (options.length === 0) return null;
    field.options = options.slice(0, MAX_OPTIONS);
  }

  if (type === "number") {
    const lower = finite(raw.lower_bound);
    const upper = finite(raw.upper_bound);
    // Bounds the wrong way round are dropped together: either could be the mistake.
    if (!(lower !== undefined && upper !== undefined && lower > upper)) {
      if (lower !== undefined) field.lowerBound = lower;
      if (upper !== undefined) field.upperBound = upper;
    }
  }

  return field;
}

/** The model's answer as a proposal Create List accepts, or `null` when nothing usable is left:
 * no Name and no Field. `symbols` is the fixed icon set the app offers. */
export function sanitizeProposal(
  value: unknown,
  symbols: readonly string[],
): ListProposal | null {
  if (typeof value !== "object" || value === null) return null;
  const raw = value as Record<string, unknown>;

  const name = capped(trimmed(raw.name), NAME_LIMIT);
  const fields = (Array.isArray(raw.fields) ? raw.fields : [])
    .map(sanitizeField)
    .filter((field): field is ProposedField => field !== null)
    .slice(0, MAX_FIELDS);
  if (name.length === 0 && fields.length === 0) return null;

  const symbol = typeof raw.symbol === "string" && symbols.includes(raw.symbol)
    ? raw.symbol
    : null;

  return {
    name,
    symbol,
    description: capped(trimmed(raw.description), LIST_DESCRIPTION_LIMIT),
    ratingEnabled: raw.rating_enabled === true,
    placesEnabled: raw.places_enabled === true,
    fields,
  };
}

/** The `output_config.format.schema` for one proposal. `symbols` is an enum, so the model can only
 * pick from the fixed set; the limits stay in prose and in `sanitizeProposal`, since structured
 * output can't carry numeric constraints. */
export function buildProposalJsonSchema(
  symbols: readonly string[],
): Record<string, unknown> {
  const nullableNumber = { anyOf: [{ type: "number" }, { type: "null" }] };
  return {
    type: "object",
    properties: {
      name: { type: "string" },
      symbol: { type: "string", enum: [...symbols] },
      description: { type: "string" },
      rating_enabled: { type: "boolean" },
      places_enabled: { type: "boolean" },
      fields: {
        type: "array",
        items: {
          type: "object",
          properties: {
            name: { type: "string" },
            type: { type: "string", enum: [...FIELD_TYPES] },
            options: { type: "array", items: { type: "string" } },
            lower_bound: nullableNumber,
            upper_bound: nullableNumber,
          },
          required: ["name", "type", "options", "lower_bound", "upper_bound"],
          additionalProperties: false,
        },
      },
    },
    required: [
      "name",
      "symbol",
      "description",
      "rating_enabled",
      "places_enabled",
      "fields",
    ],
    additionalProperties: false,
  };
}

/** The system prompt: the same for every call, so it can be cached. */
export const PROPOSAL_SYSTEM_INSTRUCTIONS =
  `You design a List for Curatr, an app where people rate and record anything. The user describes the idea for a List; you propose its Name, icon, description and Fields.

A List holds Entries. Every Entry already has a Name, a Main Photo and a Favorite mark of its own, so never propose a Field for those. Two more things belong to every Entry when the List switches them on, and are never Fields either:
- Rating: a 0-10 score. Switch it on (rating_enabled) when rating each Entry makes sense.
- Place: where the Entry happened, picked on a map. Switch it on (places_enabled) when Entries happen somewhere worth finding again.

Fields (at most ${MAX_FIELDS}; fewer is better -- only what the user would really want to record each time):
- text: free text, e.g. a description or who it was with.
- number: a number. Give lower_bound and upper_bound only when the number has natural limits (a percentage is 0-100); otherwise null. Never use a number for a price -- use a single_select of levels such as Low, Medium, High.
- date: a calendar date.
- boolean: yes or no.
- single_select: one choice from options you list (2 to ${MAX_OPTIONS} short options).
- multi_select: any number of choices from options you list (2 to ${MAX_OPTIONS} short options).
- photo: photos beyond the Entry's Main Photo.
Give options only for single_select and multi_select, and an empty array otherwise. Give bounds only for number, and null otherwise.

The Name is short (at most ${NAME_LIMIT} characters), like "Ramen Shops" or "Books I've Read". The description is one short sentence saying what the List is for. Pick the symbol that best fits the idea.

Write the Name, description, Field names and options in the language the user described the List in.

If the description is offensive, abusive, or asks for a List meant to demean or target people, decline: return an empty name, an empty description and no fields.

Respond with nothing but the JSON object the response format requires.`;
