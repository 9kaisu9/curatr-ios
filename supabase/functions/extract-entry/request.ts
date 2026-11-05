// Validates the incoming HTTP request body against #67's `{transcript, schema}` contract (plus
// `current_date`, `already_filled` for a follow-up recording, and `writing_style`), before
// any quota check or model call is attempted -- a malformed request should never spend a Voice
// Entry allowance or reach Claude at all.
import { FIELD_TYPES } from "./schema.ts";
import type {
  ExtractionArgs,
  FieldSchema,
  FieldType,
  FilledValue,
  WritingStyle,
} from "./types.ts";

const ISO_DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

const WRITING_STYLES: WritingStyle[] = ["just_the_facts", "written_up"];

export type ParsedExtractRequest =
  | {
    ok: true;
    value: ExtractionArgs;
  }
  | { ok: false; message: string };

function parseField(value: unknown, index: number): FieldSchema | string {
  if (typeof value !== "object" || value === null) {
    return `schema.fields[${index}] must be an object`;
  }
  const { id, name, type, options } = value as Record<string, unknown>;

  if (typeof id !== "string" || id.length === 0) {
    return `schema.fields[${index}].id must be a non-empty string`;
  }
  if (typeof name !== "string") {
    return `schema.fields[${index}].name must be a string`;
  }
  if (typeof type !== "string" || !FIELD_TYPES.includes(type as FieldType)) {
    return `schema.fields[${index}].type must be one of ${
      FIELD_TYPES.join(", ")
    }`;
  }
  if (options !== undefined) {
    if (
      !Array.isArray(options) ||
      !options.every((option) => typeof option === "string")
    ) {
      return `schema.fields[${index}].options must be an array of strings`;
    }
  }

  return {
    id,
    name,
    type: type as FieldType,
    options: options as string[] | undefined,
  };
}

/** `already_filled` is optional -- a first recording, and any app version from before it existed,
 * sends none -- so absent means an empty list. */
function parseAlreadyFilled(value: unknown): FilledValue[] | string {
  if (value === undefined) return [];
  if (
    !Array.isArray(value) ||
    !value.every((item) =>
      typeof item === "object" && item !== null &&
      typeof item.name === "string" && typeof item.value === "string"
    )
  ) {
    return "already_filled must be an array of {name, value} strings";
  }
  return value.map(({ name, value }) => ({ name, value }));
}

/** Parses and validates a request body into `{transcript, schema, currentDate, alreadyFilled}` -- returns a discriminated
 * result rather than throwing, so `handler.ts` can turn a failure straight into a 400 response. */
export function parseExtractRequestBody(body: unknown): ParsedExtractRequest {
  if (typeof body !== "object" || body === null) {
    return { ok: false, message: "request body must be a JSON object" };
  }

  const {
    transcript,
    schema,
    current_date: currentDate,
    already_filled: rawAlreadyFilled,
    // Optional: an app build from before Writing Style sends none, and means today's behaviour.
    writing_style: writingStyle = "just_the_facts",
  } = body as Record<
    string,
    unknown
  >;

  if (typeof transcript !== "string" || transcript.trim().length === 0) {
    return { ok: false, message: "transcript must be a non-empty string" };
  }

  // The device's own local calendar day at recording time -- resolves relative expressions
  // ("yesterday") against wherever the speaker actually is, not this function's server timezone.
  if (typeof currentDate !== "string" || !ISO_DATE_PATTERN.test(currentDate)) {
    return {
      ok: false,
      message: "current_date must be an ISO 8601 date string (YYYY-MM-DD)",
    };
  }

  if (typeof schema !== "object" || schema === null) {
    return { ok: false, message: "schema must be an object" };
  }

  const {
    fields,
    rating_enabled: ratingEnabled,
    places_enabled: placesEnabled = false,
  } = schema as Record<string, unknown>;
  if (!Array.isArray(fields)) {
    return { ok: false, message: "schema.fields must be an array" };
  }
  if (typeof ratingEnabled !== "boolean") {
    return { ok: false, message: "schema.rating_enabled must be a boolean" };
  }
  // Optional, unlike rating_enabled: an app version from before Places sends none, and means a
  // List without them.
  if (typeof placesEnabled !== "boolean") {
    return { ok: false, message: "schema.places_enabled must be a boolean" };
  }

  const parsedFields: FieldSchema[] = [];
  for (let index = 0; index < fields.length; index++) {
    const parsed = parseField(fields[index], index);
    if (typeof parsed === "string") {
      return { ok: false, message: parsed };
    }
    parsedFields.push(parsed);
  }

  const alreadyFilled = parseAlreadyFilled(rawAlreadyFilled);
  if (typeof alreadyFilled === "string") {
    return { ok: false, message: alreadyFilled };
  }

  if (!WRITING_STYLES.includes(writingStyle as WritingStyle)) {
    return {
      ok: false,
      message: `writing_style must be one of ${WRITING_STYLES.join(", ")}`,
    };
  }

  return {
    ok: true,
    value: {
      transcript,
      schema: { fields: parsedFields, ratingEnabled, placesEnabled },
      currentDate,
      alreadyFilled,
      writingStyle: writingStyle as WritingStyle,
    },
  };
}
