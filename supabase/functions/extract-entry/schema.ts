// Turns a List's Schema into the two things #67 needs to reach the model: a strict-mode JSON
// Schema (`output_config.format`) that guarantees the response's *shape*, and a plain-language
// description of the same Fields so the model knows what each schema property id (a UUID) means.
// Kept separate from claude.ts so both directions -- building the request, parsing the response --
// are testable with no network call and no Anthropic SDK involved.
import type {
  ExtractionArgs,
  ExtractionProposal,
  FieldSchema,
  FieldType,
  ListSchema,
  WritingStyle,
} from "./types.ts";

const FIELD_TYPE_LABELS: Record<FieldType, string> = {
  text: "free text",
  number: "a number",
  date: "a date",
  boolean: "yes/no",
  single_select: "Single-Select",
  multi_select: "Multi-Select",
  photo: "photo",
};

/** Every `FieldType`, derived from `FIELD_TYPE_LABELS` rather than listed again -- one fewer
 * place that must stay in sync when a Field Type is added. `request.ts` validates incoming
 * requests against this same list. */
export const FIELD_TYPES = Object.keys(FIELD_TYPE_LABELS) as FieldType[];

/** Every Field in `schema` except Photo -- Photo has no working capture yet (see `EntryDraft`'s
 * own doc comment on the Swift side) and so nothing for extraction to propose. */
function extractableFields(schema: ListSchema): FieldSchema[] {
  return schema.fields.filter((field) => field.type !== "photo");
}

function nullable(branch: Record<string, unknown>): Record<string, unknown> {
  return { anyOf: [branch, { type: "null" }] };
}

/** One JSON Schema property for `field`'s proposed value, always nullable so "not mentioned" is
 * expressible and distinct from a real value -- #5's non-negotiable requirement. */
function fieldValueSchema(field: FieldSchema): Record<string, unknown> {
  switch (field.type) {
    case "text":
      return nullable({ type: "string" });
    case "number":
      return nullable({ type: "number" });
    case "date":
      return nullable({ type: "string", format: "date" });
    case "boolean":
      return nullable({ type: "boolean" });
    case "single_select":
      return nullable({ type: "string", enum: field.options ?? [] });
    case "multi_select":
      return nullable({
        type: "array",
        items: { type: "string", enum: field.options ?? [] },
      });
    case "photo":
      throw new Error("photo Fields are not extractable");
  }
}

export interface BuiltExtractionSchema {
  jsonSchema: Record<string, unknown>;
  /** Non-Photo Field ids, in the same order as `schema.fields` -- what `field_values`' keys must
   * exactly match, per the null-in-required pattern (#18): every key is `required`, so a Field
   * genuinely not mentioned still comes back as an explicit `null` key rather than an omission. */
  fieldIds: string[];
}

/** Builds the `output_config.format.schema` sent with every extraction call -- one property per
 * non-Photo Field, `additionalProperties: false` throughout, so `strict` mode guarantees a
 * response `parseExtractionText` can trust without re-validating types by hand. */
export function buildExtractionJsonSchema(
  schema: ListSchema,
): BuiltExtractionSchema {
  const fields = extractableFields(schema);
  const properties: Record<string, unknown> = {};
  for (const field of fields) {
    properties[field.id] = fieldValueSchema(field);
  }
  const fieldIds = fields.map((field) => field.id);

  const topProperties: Record<string, unknown> = {
    name: nullable({ type: "string" }),
    field_values: {
      type: "object",
      properties,
      required: fieldIds,
      additionalProperties: false,
    },
  };
  const required = ["name", "field_values"];
  // Unlike Rating and Place, always asked: every List has Favorites (#192), with no Schema switch.
  // A plain boolean rather than a nullable one -- not saying it's a favourite is simply `false`.
  topProperties.favorite = { type: "boolean" };
  required.push("favorite");
  // Omitted entirely (not just left nullable) when this List has no Rating -- the model gets no
  // slot to fill rather than a slot it's told to always leave null, matching how Photo Fields are
  // never in `properties` at all either.
  if (schema.ratingEnabled) {
    // No `minimum`/`maximum` here -- Anthropic's structured-output schema explicitly doesn't
    // support numerical constraints (a 400 the API itself rejects the whole request for, not a
    // per-field validation issue). The 0-10 scale is enforced only by prose, in
    // `EXTRACTION_SYSTEM_INSTRUCTIONS` -- the same unenforced-in-schema treatment a plain Number
    // Field's `lowerBound`/`upperBound` already gets in `fieldValueSchema`.
    topProperties.rating = nullable({ type: "number" });
    required.push("rating");
  }
  // The same for a List without Places. The model only ever proposes a phrase: turning it into a
  // real place is the app's job, with Apple's place search (#139).
  if (schema.placesEnabled) {
    topProperties.place = nullable({ type: "string" });
    required.push("place");
  }

  return {
    jsonSchema: {
      type: "object",
      properties: topProperties,
      required,
      additionalProperties: false,
    },
    fieldIds,
  };
}

/** The frozen half of the system prompt -- identical on every call, regardless of List, so it's
 * the first `cache_control` breakpoint (#18: "explicit cache_control breakpoints on the system
 * prompt + List Schema prefix"). Extraction rules only; the Schema-derived half that follows it
 * (`buildSchemaDescription`) is what varies per List. */
export const EXTRACTION_SYSTEM_INSTRUCTIONS =
  `You are extracting structured data for a Curatr Entry from a spoken Voice Entry transcript.

Rules:
- Only extract a value for something the transcript actually states. If a Field, or the Entry's Name, genuinely isn't mentioned, return null for it -- never guess, infer, or make up a value.
- For a Single-Select Field, choose exactly one option from the list given for that Field, or null if none was mentioned. Never invent an option that isn't listed.
- For a Multi-Select Field, return an array of every listed option the transcript mentioned, or null if none was mentioned.
- For a numeric Field, return the value only if a number was explicitly stated. Never round, clamp, guess a range's midpoint, or otherwise estimate.
- For a date Field, return an ISO 8601 date (YYYY-MM-DD) if the transcript states either an explicit date ("March 3rd 2026") or a relative one ("yesterday", "last Tuesday", "this morning") -- resolve a relative expression against the reference date given at the start of the user message. Return null only if neither was stated; never guess a date from context alone.
- The Entry's Name is the thing being entered -- typically the first proper noun or subject of the sentence (e.g. a restaurant, book, or place name). Propose it even when nothing else in the transcript maps to a Field.
- If asked for a Rating, return it only when the speaker states an explicit rating (e.g. "eight out of ten", "4 out of 5 stars", "a solid seven"). This List's Rating is always on a 0-10 scale: convert an explicitly stated rating given on a different scale onto 0-10 proportionally (e.g. "4 out of 5" becomes 8), but never infer a Rating from general sentiment alone ("it was amazing" is not a Rating on its own), and never round beyond one decimal place.
- If asked for a place, return where the speaker says this happened, worded as they said it -- the name of a restaurant, shop or other spot, a street, a neighbourhood, a town, with whatever they gave to pin it down (e.g. "Padella in Borough", "the bakery on Rue Cler") -- so it can be looked up on a map. Return null if no place was stated; never guess one from the Entry's Name alone.
- Set favorite to true only when the speaker explicitly calls this Entry a favourite (e.g. "it's one of my favourites", "an all-time favourite", "this goes straight on my favourites"). Otherwise set it to false -- never infer it from enthusiasm, a high Rating, or "best I've ever had" on its own.
- If the user message lists values already filled, the speaker is adding to an Entry they've started: return null for each of those unless this transcript clearly changes it ("actually, make it a seven"), and don't take a new Name from a passing mention.
- Respond with nothing but the JSON object the response format requires -- no commentary before or after it.`;

/** The Schema-derived prefix named in #18/#67: byte-identical across every Voice Entry for a
 * given List, so it's the block `claude.ts` attaches a `cache_control` breakpoint to. Maps each
 * JSON Schema property id back to the Field it names -- the id alone is an opaque UUID. */
export function buildSchemaDescription(schema: ListSchema): string {
  const lines = extractableFields(schema).map((field) => {
    const typeLabel = FIELD_TYPE_LABELS[field.type];
    const optionsSuffix = field.options?.length
      ? ` -- choose only from: ${field.options.join(", ")}`
      : "";
    return `- ${field.id}: "${field.name}" (${typeLabel})${optionsSuffix}`;
  });
  return [
    "This List's Fields. Propose exactly one value per id below, keyed by that id in field_values:",
    ...lines,
  ].join("\n");
}

/** What Written up adds (CONTEXT.md, Writing Style). The same for every List, but it can't join
 * `EXTRACTION_SYSTEM_INSTRUCTIONS`: that block has to stay byte-identical for Just the facts, so
 * it's a block of its own that only Written up sends. */
const WRITTEN_UP_INSTRUCTIONS =
  `This List's Writing Style is Written up. It changes how free text Fields are worded and nothing else: the Name, Rating, place, favorite, and every number, date, yes/no, Single-Select and Multi-Select value come back exactly as the rules above say.

For a free text Field:
- Write what the speaker said about it as clear, readable sentences, in the language they spoke: fix the grammar, drop filler and false starts, and join fragments together.
- Reword only. Add no fact, opinion, detail or adjective the speaker didn't express, and don't make what they said stronger or weaker than they said it. Leave out nothing they said about this Field.
- Keep a short answer short. If all they gave was a word or a phrase ("flat white"), return just that, not a sentence about it.
- If they said nothing about it, return null.

If the user message lists a free text Field as already filled and this transcript adds something to it, return the whole Field rewritten as one text: everything already in it plus the new remark, still reword only. What's already in it counts as stated, so keep all of it, and returning only the new remark would lose the rest. This replaces the rule about returning null for that Field. If this transcript adds nothing to it, return null as usual.`;

interface SystemBlock {
  type: "text";
  text: string;
  cache_control: { type: "ephemeral" };
}

/** The system prompt, in the order it's cached: the frozen instructions, this List's Fields, and
 * for Written up its own rules. Just the facts sends exactly the first two. */
export function buildSystemBlocks(
  schema: ListSchema,
  writingStyle: WritingStyle,
): SystemBlock[] {
  const texts = [EXTRACTION_SYSTEM_INSTRUCTIONS, buildSchemaDescription(schema)];
  if (writingStyle === "written_up") {
    texts.push(WRITTEN_UP_INSTRUCTIONS);
  }
  return texts.map((text) => ({
    type: "text",
    text,
    cache_control: { type: "ephemeral" },
  }));
}

/** The per-call user message: the reference date and the transcript, plus -- for a follow-up
 * recording -- what's already filled. All of it varies per call, so none of it can live in the
 * cached system blocks; it's labelled so the model doesn't mistake any of it for something the
 * speaker said. */
export function buildUserMessage(
  { transcript, currentDate, alreadyFilled, writingStyle }:
    & Pick<ExtractionArgs, "transcript" | "currentDate" | "alreadyFilled">
    & Partial<Pick<ExtractionArgs, "writingStyle">>,
): string {
  const parts = [`Reference date (today): ${currentDate}`];
  if (alreadyFilled.length > 0) {
    parts.push(
      [
        writingStyle === "written_up"
          ? "Already filled (return null for these unless the transcript changes them or, for a free text Field, adds to it -- then return that Field's whole text, what's here plus the addition):"
          : "Already filled (return null for these unless the transcript changes them):",
        ...alreadyFilled.map(({ name, value }) => `- ${name}: ${value}`),
      ].join("\n"),
    );
  }
  parts.push(`Transcript: ${transcript}`);
  return parts.join("\n\n");
}

/** Parses and shape-checks the model's raw text response against `fieldIds`. `strict` mode
 * already guarantees the *type* of each value; this only guards against the response failing to
 * arrive as valid JSON at all (a refusal, or truncation at `max_tokens`) and against a caller
 * passing the wrong `fieldIds` for the schema that produced the response. */
export function parseExtractionText(
  raw: string,
  fieldIds: string[],
): ExtractionProposal {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error("extraction response was not valid JSON");
  }

  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    throw new Error("extraction response was not a JSON object");
  }

  const { name, rating, place, favorite, field_values: fieldValues } = parsed as Record<
    string,
    unknown
  >;

  if (name !== null && typeof name !== "string") {
    throw new Error("extraction response's name was neither a string nor null");
  }
  // `rating` is absent entirely from a response for a List with Rating off (see
  // `buildExtractionJsonSchema`) -- treated the same as an explicit null, never an error.
  if (rating !== undefined && rating !== null && typeof rating !== "number") {
    throw new Error("extraction response's rating was neither a number nor null");
  }
  // Absent for a List without Places, the same as Rating.
  if (place !== undefined && place !== null && typeof place !== "string") {
    throw new Error("extraction response's place was neither a string nor null");
  }
  // Always asked for, but a response without it reads as "not a favourite" rather than failing.
  if (favorite !== undefined && typeof favorite !== "boolean") {
    throw new Error("extraction response's favorite was not a boolean");
  }
  if (
    typeof fieldValues !== "object" || fieldValues === null ||
    Array.isArray(fieldValues)
  ) {
    throw new Error("extraction response's field_values was not a JSON object");
  }

  const fieldValuesRecord = fieldValues as Record<string, unknown>;
  for (const id of fieldIds) {
    if (!(id in fieldValuesRecord)) {
      throw new Error(`extraction response was missing Field ${id}`);
    }
  }

  return {
    name,
    rating: (rating as number | null | undefined) ?? null,
    place: (place as string | null | undefined) ?? null,
    favorite: (favorite as boolean | undefined) ?? false,
    fieldValues: fieldValuesRecord,
  };
}
