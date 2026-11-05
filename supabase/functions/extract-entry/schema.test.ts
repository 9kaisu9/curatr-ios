// deno-lint-ignore-file no-explicit-any -- these tests probe the built JSON Schema's shape, which
// is intentionally typed as Record<string, unknown> outside tests (see schema.ts's doc comment).
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import {
  buildExtractionJsonSchema,
  buildSchemaDescription,
  buildSystemBlocks,
  buildUserMessage,
  EXTRACTION_SYSTEM_INSTRUCTIONS,
  parseExtractionText,
} from "./schema.ts";
import type { ListSchema } from "./types.ts";

const SAMPLE_SCHEMA: ListSchema = {
  fields: [
    { id: "f-text", name: "Notes", type: "text" },
    { id: "f-number", name: "Price", type: "number" },
    { id: "f-date", name: "Visited", type: "date" },
    { id: "f-boolean", name: "Would Return", type: "boolean" },
    {
      id: "f-single",
      name: "Cuisine",
      type: "single_select",
      options: ["Italian", "Thai"],
    },
    {
      id: "f-multi",
      name: "Tags",
      type: "multi_select",
      options: ["Cozy", "Loud"],
    },
    { id: "f-photo", name: "Photos", type: "photo" },
  ],
  ratingEnabled: false,
  placesEnabled: false,
};

Deno.test("buildExtractionJsonSchema excludes Photo Fields entirely", () => {
  const { jsonSchema, fieldIds } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  assertEquals(fieldIds.includes("f-photo"), false);
  const fieldValueProperties =
    (jsonSchema as any).properties.field_values.properties;
  assertEquals("f-photo" in fieldValueProperties, false);
});

Deno.test("buildExtractionJsonSchema marks every non-Photo Field required but nullable (null-in-required)", () => {
  const { jsonSchema, fieldIds } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const fieldValues = (jsonSchema as any).properties.field_values;
  assertEquals(fieldValues.required.sort(), fieldIds.sort());
  assertEquals(fieldValues.additionalProperties, false);
  for (const id of fieldIds) {
    const property = fieldValues.properties[id];
    assertEquals(Array.isArray(property.anyOf), true);
    assertEquals(
      property.anyOf.some((branch: any) => branch.type === "null"),
      true,
    );
  }
});

Deno.test("buildExtractionJsonSchema top-level requires name, favorite and field_values, forbids extras", () => {
  const { jsonSchema } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const schema = jsonSchema as any;
  assertEquals(schema.required.sort(), ["favorite", "field_values", "name"]);
  assertEquals(schema.additionalProperties, false);
  assertEquals(
    schema.properties.name.anyOf.some((b: any) => b.type === "null"),
    true,
  );
});

Deno.test("buildExtractionJsonSchema omits rating entirely when the List has no Rating", () => {
  const { jsonSchema } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const schema = jsonSchema as any;
  assertEquals("rating" in schema.properties, false);
  assertEquals(schema.required.includes("rating"), false);
});

Deno.test("buildExtractionJsonSchema adds a nullable rating property when the List has a Rating", () => {
  const { jsonSchema } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, ratingEnabled: true });
  const schema = jsonSchema as any;
  assertEquals(schema.required.includes("rating"), true);
  // No minimum/maximum: Anthropic's structured-output schema doesn't support numerical
  // constraints -- see schema.ts's comment on this. The 0-10 scale is enforced by prose only.
  const numberBranch = schema.properties.rating.anyOf.find((b: any) => b.type === "number");
  assertEquals("minimum" in numberBranch, false);
  assertEquals("maximum" in numberBranch, false);
  assertEquals(
    schema.properties.rating.anyOf.some((b: any) => b.type === "null"),
    true,
  );
});

Deno.test("buildExtractionJsonSchema omits place entirely when the List doesn't use Places", () => {
  const schema = buildExtractionJsonSchema(SAMPLE_SCHEMA).jsonSchema as any;
  assertEquals("place" in schema.properties, false);
  assertEquals(schema.required.includes("place"), false);
});

Deno.test("buildExtractionJsonSchema asks for a nullable place phrase when the List uses Places", () => {
  const schema = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, placesEnabled: true })
    .jsonSchema as any;
  assertEquals(schema.required.includes("place"), true);
  assertEquals(schema.properties.place, { anyOf: [{ type: "string" }, { type: "null" }] });
});

Deno.test("EXTRACTION_SYSTEM_INSTRUCTIONS tells the model what a place phrase is", () => {
  assertEquals(EXTRACTION_SYSTEM_INSTRUCTIONS.includes("If asked for a place"), true);
});

Deno.test("parseExtractionText carries through a proposed place phrase", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, placesEnabled: true });
  const raw = JSON.stringify({
    name: "Padella",
    place: "Padella in Borough",
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  assertEquals(parseExtractionText(raw, fieldIds).place, "Padella in Borough");
});

Deno.test("parseExtractionText defaults place to null when the response omits it (Places off)", () => {
  const { fieldIds } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const raw = JSON.stringify({
    name: null,
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  assertEquals(parseExtractionText(raw, fieldIds).place, null);
});

Deno.test("parseExtractionText rejects a place that is neither a string nor null", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, placesEnabled: true });
  const raw = JSON.stringify({
    name: null,
    place: 42,
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  assertThrows(() => parseExtractionText(raw, fieldIds));
});

Deno.test("buildExtractionJsonSchema always asks whether the Entry is a Favorite, whatever the Schema", () => {
  for (const schema of [SAMPLE_SCHEMA, { fields: [], ratingEnabled: true, placesEnabled: true }]) {
    const { jsonSchema } = buildExtractionJsonSchema(schema) as any;
    assertEquals(jsonSchema.properties.favorite, { type: "boolean" });
    assertEquals(jsonSchema.required.includes("favorite"), true);
  }
});

Deno.test("EXTRACTION_SYSTEM_INSTRUCTIONS proposes a Favorite only when the speaker says so", () => {
  assertEquals(EXTRACTION_SYSTEM_INSTRUCTIONS.includes("favourite"), true);
  assertEquals(EXTRACTION_SYSTEM_INSTRUCTIONS.includes("never infer it"), true);
});

Deno.test("parseExtractionText carries through a proposed Favorite", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, fields: [] });
  const raw = JSON.stringify({ name: "Bao", favorite: true, field_values: {} });
  assertEquals(parseExtractionText(raw, fieldIds).favorite, true);
});

Deno.test("parseExtractionText reads a missing favorite as not one", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, fields: [] });
  const raw = JSON.stringify({ name: "Bao", field_values: {} });
  assertEquals(parseExtractionText(raw, fieldIds).favorite, false);
});

Deno.test("parseExtractionText rejects a favorite that is not a boolean", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, fields: [] });
  const raw = JSON.stringify({ name: "Bao", favorite: "yes", field_values: {} });
  assertThrows(() => parseExtractionText(raw, fieldIds), Error, "favorite");
});

Deno.test("buildExtractionJsonSchema renders a Single-Select Field as a nullable enum of its options", () => {
  const { jsonSchema } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const property =
    (jsonSchema as any).properties.field_values.properties["f-single"];
  const stringBranch = property.anyOf.find((b: any) => b.type === "string");
  assertEquals(stringBranch.enum, ["Italian", "Thai"]);
});

Deno.test("buildExtractionJsonSchema renders a Multi-Select Field as a nullable array of its options", () => {
  const { jsonSchema } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const property =
    (jsonSchema as any).properties.field_values.properties["f-multi"];
  const arrayBranch = property.anyOf.find((b: any) => b.type === "array");
  assertEquals(arrayBranch.items.enum, ["Cozy", "Loud"]);
});

Deno.test("buildExtractionJsonSchema renders a Date Field with the date format", () => {
  const { jsonSchema } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const property =
    (jsonSchema as any).properties.field_values.properties["f-date"];
  const stringBranch = property.anyOf.find((b: any) => b.type === "string");
  assertEquals(stringBranch.format, "date");
});

Deno.test("buildSchemaDescription names every non-Photo Field by id, name, and type", () => {
  const description = buildSchemaDescription(SAMPLE_SCHEMA);
  assertEquals(description.includes("f-text"), true);
  assertEquals(description.includes("Notes"), true);
  assertEquals(description.includes("f-photo"), false);
});

Deno.test("buildSchemaDescription lists a Single-Select Field's options for the model to choose from", () => {
  const description = buildSchemaDescription(SAMPLE_SCHEMA);
  assertEquals(description.includes("Italian"), true);
  assertEquals(description.includes("Thai"), true);
});

Deno.test("parseExtractionText accepts a schema-conformant response with every Field left null", () => {
  const { fieldIds } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const raw = JSON.stringify({
    name: null,
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  const proposal = parseExtractionText(raw, fieldIds);
  assertEquals(proposal.name, null);
  assertEquals(proposal.rating, null);
  for (const id of fieldIds) {
    assertEquals(proposal.fieldValues[id], null);
  }
});

Deno.test("parseExtractionText carries through a proposed name, rating, and mixed Field values", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, ratingEnabled: true });
  const raw = JSON.stringify({
    name: "Trattoria Roma",
    rating: 8,
    field_values: {
      "f-text": null,
      "f-number": 42,
      "f-date": "2026-09-29",
      "f-boolean": true,
      "f-single": "Italian",
      "f-multi": ["Cozy"],
    },
  });
  const proposal = parseExtractionText(raw, fieldIds);
  assertEquals(proposal.name, "Trattoria Roma");
  assertEquals(proposal.rating, 8);
  assertEquals(proposal.fieldValues["f-number"], 42);
  assertEquals(proposal.fieldValues["f-single"], "Italian");
  assertEquals(proposal.fieldValues["f-multi"], ["Cozy"]);
});

Deno.test("parseExtractionText defaults rating to null when the response omits it (Rating off)", () => {
  const { fieldIds } = buildExtractionJsonSchema(SAMPLE_SCHEMA);
  const raw = JSON.stringify({
    name: null,
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  const proposal = parseExtractionText(raw, fieldIds);
  assertEquals(proposal.rating, null);
});

Deno.test("parseExtractionText rejects a rating that is neither a number nor null", () => {
  const { fieldIds } = buildExtractionJsonSchema({ ...SAMPLE_SCHEMA, ratingEnabled: true });
  const raw = JSON.stringify({
    name: null,
    rating: "eight",
    field_values: Object.fromEntries(fieldIds.map((id) => [id, null])),
  });
  assertThrows(() => parseExtractionText(raw, fieldIds));
});

Deno.test("parseExtractionText rejects non-JSON text", () => {
  assertThrows(() => parseExtractionText("not json", []));
});

Deno.test("parseExtractionText rejects a response missing a required Field key", () => {
  const raw = JSON.stringify({ name: null, field_values: {} });
  assertThrows(() => parseExtractionText(raw, ["f-text"]));
});

Deno.test("parseExtractionText rejects a response shaped as an array", () => {
  assertThrows(() => parseExtractionText("[]", []));
});

Deno.test("EXTRACTION_SYSTEM_INSTRUCTIONS is frozen text with no per-call interpolation", () => {
  assertEquals(typeof EXTRACTION_SYSTEM_INSTRUCTIONS, "string");
  assertEquals(EXTRACTION_SYSTEM_INSTRUCTIONS.includes("null"), true);
  // Byte-identical across calls is what makes it cacheable -- guard against an accidental
  // timestamp/UUID creeping in and silently invalidating the cache (see shared/prompt-caching.md).
  assertEquals(EXTRACTION_SYSTEM_INSTRUCTIONS.includes("${"), false);
});

Deno.test("buildUserMessage gives the reference date and the transcript", () => {
  assertEquals(
    buildUserMessage({
      transcript: "Padella, eight out of ten",
      currentDate: "2026-09-30",
      alreadyFilled: [],
    }),
    "Reference date (today): 2026-09-30\n\nTranscript: Padella, eight out of ten",
  );
});

Deno.test("buildUserMessage lists what an earlier recording already filled", () => {
  assertEquals(
    buildUserMessage({
      transcript: "also it was loud",
      currentDate: "2026-09-30",
      alreadyFilled: [
        { name: "Name", value: "Padella" },
        { name: "Rating", value: "8.0" },
      ],
    }),
    "Reference date (today): 2026-09-30\n\n" +
      "Already filled (return null for these unless the transcript changes them):\n" +
      "- Name: Padella\n- Rating: 8.0\n\n" +
      "Transcript: also it was loud",
  );
});

Deno.test("buildUserMessage on Written up tells the model a filled Text Field can come back whole", () => {
  const message = buildUserMessage({
    transcript: "also it was loud",
    currentDate: "2026-09-30",
    alreadyFilled: [{ name: "Notes", value: "The pasta came out fast." }],
    writingStyle: "written_up",
  });
  assertEquals(
    message,
    "Reference date (today): 2026-09-30\n\n" +
      "Already filled (return null for these unless the transcript changes them or, for a free text Field, adds to it -- then return that Field's whole text, what's here plus the addition):\n" +
      "- Notes: The pasta came out fast.\n\n" +
      "Transcript: also it was loud",
  );
});

Deno.test("buildUserMessage on Just the facts words what's already filled as it always has", () => {
  const message = buildUserMessage({
    transcript: "also it was loud",
    currentDate: "2026-09-30",
    alreadyFilled: [{ name: "Notes", value: "The pasta came out fast." }],
    writingStyle: "just_the_facts",
  });
  assertEquals(
    message,
    "Reference date (today): 2026-09-30\n\n" +
      "Already filled (return null for these unless the transcript changes them):\n" +
      "- Notes: The pasta came out fast.\n\n" +
      "Transcript: also it was loud",
  );
});

const SYSTEM_SCHEMA: ListSchema = {
  fields: [{ id: "f-notes", name: "Notes", type: "text" }],
  ratingEnabled: false,
  placesEnabled: false,
};

const TODAYS_SCHEMA_BLOCK =
  'This List\'s Fields. Propose exactly one value per id below, keyed by that id in field_values:\n- f-notes: "Notes" (free text)';

Deno.test("Just the facts sends the system prompt blocks it always has, byte for byte", async () => {
  const blocks = buildSystemBlocks(SYSTEM_SCHEMA, "just_the_facts");
  assertEquals(blocks.length, 2);
  // The SHA-256 of the frozen instructions as they stood before Writing Style: any edit to them
  // would change every existing List's behaviour and start a fresh prompt cache.
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(blocks[0].text),
  );
  assertEquals(
    Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join(""),
    "aa19ef78890a144915300e55de5ae90ee3f511fe2d355391cc4bb59f2d8d520f",
  );
  assertEquals(blocks[1].text, TODAYS_SCHEMA_BLOCK);
});

Deno.test("Written up keeps both of those blocks first and adds its rules after them", () => {
  const facts = buildSystemBlocks(SYSTEM_SCHEMA, "just_the_facts");
  const writtenUp = buildSystemBlocks(SYSTEM_SCHEMA, "written_up");
  assertEquals(writtenUp.slice(0, 2), facts);
  assertEquals(writtenUp.length, 3);
});

Deno.test("Written up's rules say the same for every List, and every block is a cache breakpoint", () => {
  const other: ListSchema = {
    fields: [{ id: "f-other", name: "Other", type: "number" }],
    ratingEnabled: true,
    placesEnabled: true,
  };
  assertEquals(
    buildSystemBlocks(SYSTEM_SCHEMA, "written_up")[2],
    buildSystemBlocks(other, "written_up")[2],
  );
  for (const block of buildSystemBlocks(SYSTEM_SCHEMA, "written_up")) {
    assertEquals(block.cache_control, { type: "ephemeral" });
  }
});
