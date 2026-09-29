// Turns a List's Schema into the two things #67 needs to reach the model: a strict-mode JSON
// Schema (`output_config.format`) that guarantees the response's *shape*, and a plain-language
// description of the same Fields so the model knows what each schema property id (a UUID) means.
// Kept separate from claude.ts so both directions -- building the request, parsing the response --
// are testable with no network call and no Anthropic SDK involved.
import type {
  ExtractionProposal,
  FieldSchema,
  FieldType,
  ListSchema,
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

  return {
    jsonSchema: {
      type: "object",
      properties: {
        name: nullable({ type: "string" }),
        field_values: {
          type: "object",
          properties,
          required: fieldIds,
          additionalProperties: false,
        },
      },
      required: ["name", "field_values"],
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
- For a date Field, return an ISO 8601 date (YYYY-MM-DD) only if a specific date was stated.
- The Entry's Name is the thing being entered -- typically the first proper noun or subject of the sentence (e.g. a restaurant, book, or place name). Propose it even when nothing else in the transcript maps to a Field.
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

  const { name, field_values: fieldValues } = parsed as Record<string, unknown>;

  if (name !== null && typeof name !== "string") {
    throw new Error("extraction response's name was neither a string nor null");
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

  return { name, fieldValues: fieldValuesRecord };
}
