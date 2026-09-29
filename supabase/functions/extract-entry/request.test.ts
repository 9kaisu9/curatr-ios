import { assertEquals } from "jsr:@std/assert@1";
import { parseExtractRequestBody } from "./request.ts";

Deno.test("parseExtractRequestBody accepts a transcript and a Schema with every Field Type", () => {
  const body = {
    transcript: "A cozy Italian place, would go back.",
    schema: {
      fields: [
        {
          id: "f1",
          name: "Cuisine",
          type: "single_select",
          options: ["Italian", "Thai"],
        },
        { id: "f2", name: "Notes", type: "text" },
      ],
    },
  };
  const result = parseExtractRequestBody(body);
  assertEquals(result.ok, true);
  if (result.ok) {
    assertEquals(result.value.transcript, body.transcript);
    assertEquals(result.value.schema.fields.length, 2);
  }
});

Deno.test("parseExtractRequestBody accepts an empty Schema (a List with no Fields yet)", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    schema: { fields: [] },
  });
  assertEquals(result.ok, true);
});

Deno.test("parseExtractRequestBody rejects a missing transcript", () => {
  const result = parseExtractRequestBody({ schema: { fields: [] } });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a blank transcript", () => {
  const result = parseExtractRequestBody({
    transcript: "   ",
    schema: { fields: [] },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a missing schema", () => {
  const result = parseExtractRequestBody({ transcript: "hello" });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a Field with an unknown type", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    schema: { fields: [{ id: "f1", name: "X", type: "essay" }] },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a select Field with a non-array options value", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    schema: {
      fields: [{
        id: "f1",
        name: "X",
        type: "single_select",
        options: "Italian",
      }],
    },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a non-object body", () => {
  const result = parseExtractRequestBody("hello");
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a Field missing an id", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    schema: { fields: [{ name: "X", type: "text" }] },
  });
  assertEquals(result.ok, false);
});
