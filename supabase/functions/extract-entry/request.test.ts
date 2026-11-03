import { assertEquals } from "jsr:@std/assert@1";
import { parseExtractRequestBody } from "./request.ts";

const TODAY = "2026-09-30";

Deno.test("parseExtractRequestBody accepts a transcript and a Schema with every Field Type", () => {
  const body = {
    transcript: "A cozy Italian place, would go back.",
    current_date: TODAY,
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
      rating_enabled: true,
    },
  };
  const result = parseExtractRequestBody(body);
  assertEquals(result.ok, true);
  if (result.ok) {
    assertEquals(result.value.transcript, body.transcript);
    assertEquals(result.value.currentDate, TODAY);
    assertEquals(result.value.schema.fields.length, 2);
    assertEquals(result.value.schema.ratingEnabled, true);
    assertEquals(result.value.schema.placesEnabled, false);
  }
});

Deno.test("parseExtractRequestBody reads no places_enabled as a List without Places", () => {
  // An app version from before Places sends none.
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok && result.value.schema.placesEnabled, false);
});

Deno.test("parseExtractRequestBody accepts places_enabled", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false, places_enabled: true },
  });
  assertEquals(result.ok && result.value.schema.placesEnabled, true);
});

Deno.test("parseExtractRequestBody rejects a non-boolean places_enabled", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false, places_enabled: "yes" },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody accepts an empty Schema (a List with no Fields yet)", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok, true);
});

Deno.test("parseExtractRequestBody rejects a missing transcript", () => {
  const result = parseExtractRequestBody({
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a blank transcript", () => {
  const result = parseExtractRequestBody({
    transcript: "   ",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a missing schema", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a missing current_date", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a current_date that isn't YYYY-MM-DD", () => {
  const cases = ["09/30/2026", "2026-9-30", "yesterday", "2026-09-30T00:00:00Z"];
  for (const currentDate of cases) {
    const result = parseExtractRequestBody({
      transcript: "hello",
      current_date: currentDate,
      schema: { fields: [], rating_enabled: false },
    });
    assertEquals(result.ok, false, `expected "${currentDate}" to be rejected`);
  }
});

Deno.test("parseExtractRequestBody rejects a Field with an unknown type", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: {
      fields: [{ id: "f1", name: "X", type: "essay" }],
      rating_enabled: false,
    },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a select Field with a non-array options value", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: {
      fields: [{
        id: "f1",
        name: "X",
        type: "single_select",
        options: "Italian",
      }],
      rating_enabled: false,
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
    current_date: TODAY,
    schema: { fields: [{ name: "X", type: "text" }], rating_enabled: false },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a missing rating_enabled", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [] },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody rejects a non-boolean rating_enabled", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: "yes" },
  });
  assertEquals(result.ok, false);
});

Deno.test("parseExtractRequestBody reads no already_filled as an empty list", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok && result.value.alreadyFilled, []);
});

Deno.test("parseExtractRequestBody accepts already_filled name/value pairs", () => {
  const alreadyFilled = [
    { name: "Name", value: "Padella" },
    { name: "Cuisine", value: "Italian" },
  ];
  const result = parseExtractRequestBody({
    transcript: "also it was loud",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
    already_filled: alreadyFilled,
  });
  assertEquals(result.ok && result.value.alreadyFilled, alreadyFilled);
});

Deno.test("parseExtractRequestBody rejects a malformed already_filled", () => {
  const cases = [
    "Name: Padella",
    [{ name: "Name" }],
    [{ name: 1, value: "Padella" }],
  ];
  for (const alreadyFilled of cases) {
    const result = parseExtractRequestBody({
      transcript: "hello",
      current_date: TODAY,
      schema: { fields: [], rating_enabled: false },
      already_filled: alreadyFilled,
    });
    assertEquals(result.ok, false);
  }
});

Deno.test("parseExtractRequestBody reads no writing_style as Just the facts, as an older app build sends", () => {
  const result = parseExtractRequestBody({
    transcript: "hello",
    current_date: TODAY,
    schema: { fields: [], rating_enabled: false },
  });
  assertEquals(result.ok && result.value.writingStyle, "just_the_facts");
});

Deno.test("parseExtractRequestBody accepts both Writing Styles", () => {
  for (const style of ["just_the_facts", "written_up"] as const) {
    const result = parseExtractRequestBody({
      transcript: "hello",
      current_date: TODAY,
      schema: { fields: [], rating_enabled: false },
      writing_style: style,
    });
    assertEquals(result.ok && result.value.writingStyle, style);
  }
});

Deno.test("parseExtractRequestBody rejects an unknown writing_style", () => {
  for (const style of ["food_critic", "", null, 1]) {
    const result = parseExtractRequestBody({
      transcript: "hello",
      current_date: TODAY,
      schema: { fields: [], rating_enabled: false },
      writing_style: style,
    });
    assertEquals(result.ok, false);
  }
});
