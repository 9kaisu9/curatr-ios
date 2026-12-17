import { assertEquals } from "jsr:@std/assert@1";
import { sanitizeProposal } from "./proposal.ts";

const SYMBOLS = ["fork.knife", "book", "flame"];

function raw(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    name: "Ramen",
    symbol: "fork.knife",
    description: "Bowls worth the queue",
    rating_enabled: true,
    places_enabled: true,
    fields: [
      {
        name: "Broth",
        type: "single_select",
        options: ["Tonkotsu", "Shoyu"],
        lower_bound: null,
        upper_bound: null,
      },
    ],
    ...overrides,
  };
}

Deno.test("keeps a well-formed proposal as it is", () => {
  assertEquals(sanitizeProposal(raw(), SYMBOLS), {
    name: "Ramen",
    symbol: "fork.knife",
    description: "Bowls worth the queue",
    ratingEnabled: true,
    placesEnabled: true,
    fields: [{
      name: "Broth",
      type: "single_select",
      options: ["Tonkotsu", "Shoyu"],
    }],
  });
});

Deno.test("drops a Field of a type the builder doesn't know, keeping the rest", () => {
  const proposal = sanitizeProposal(
    raw({
      fields: [
        {
          name: "Mood",
          type: "emoji",
          options: [],
          lower_bound: null,
          upper_bound: null,
        },
        {
          name: "Notes",
          type: "text",
          options: [],
          lower_bound: null,
          upper_bound: null,
        },
      ],
    }),
    SYMBOLS,
  );
  assertEquals(proposal?.fields, [{ name: "Notes", type: "text" }]);
});

Deno.test("drops a Select with no usable Options", () => {
  const proposal = sanitizeProposal(
    raw({
      fields: [
        {
          name: "Broth",
          type: "single_select",
          options: [],
          lower_bound: null,
          upper_bound: null,
        },
        {
          name: "Toppings",
          type: "multi_select",
          options: ["  ", ""],
          lower_bound: null,
          upper_bound: null,
        },
        {
          name: "Spicy",
          type: "boolean",
          options: [],
          lower_bound: null,
          upper_bound: null,
        },
      ],
    }),
    SYMBOLS,
  );
  assertEquals(proposal?.fields, [{ name: "Spicy", type: "boolean" }]);
});

Deno.test("trims a Select's Options and drops repeats", () => {
  const proposal = sanitizeProposal(
    raw({
      fields: [
        {
          name: "Broth",
          type: "single_select",
          options: [" Shoyu ", "Shoyu", "Miso"],
          lower_bound: null,
          upper_bound: null,
        },
      ],
    }),
    SYMBOLS,
  );
  assertEquals(proposal?.fields, [{
    name: "Broth",
    type: "single_select",
    options: ["Shoyu", "Miso"],
  }]);
});

Deno.test("drops Number bounds the wrong way round but keeps the Field", () => {
  const proposal = sanitizeProposal(
    raw({
      fields: [
        {
          name: "Price",
          type: "number",
          options: [],
          lower_bound: 30,
          upper_bound: 5,
        },
        {
          name: "Heat",
          type: "number",
          options: [],
          lower_bound: 1,
          upper_bound: 10,
        },
        {
          name: "Queue",
          type: "number",
          options: [],
          lower_bound: 0,
          upper_bound: null,
        },
      ],
    }),
    SYMBOLS,
  );
  assertEquals(proposal?.fields, [
    { name: "Price", type: "number" },
    { name: "Heat", type: "number", lowerBound: 1, upperBound: 10 },
    { name: "Queue", type: "number", lowerBound: 0 },
  ]);
});

Deno.test("keeps only the first 8 Fields", () => {
  const fields = Array.from({ length: 11 }, (_, i) => ({
    name: `Field ${i + 1}`,
    type: "text",
    options: [],
    lower_bound: null,
    upper_bound: null,
  }));
  const proposal = sanitizeProposal(raw({ fields }), SYMBOLS);
  assertEquals(proposal?.fields.map((f) => f.name), [
    "Field 1",
    "Field 2",
    "Field 3",
    "Field 4",
    "Field 5",
    "Field 6",
    "Field 7",
    "Field 8",
  ]);
});

Deno.test("drops a nameless Field, and options and bounds that don't belong to its type", () => {
  const proposal = sanitizeProposal(
    raw({
      fields: [
        {
          name: "  ",
          type: "text",
          options: [],
          lower_bound: null,
          upper_bound: null,
        },
        {
          name: "Visited",
          type: "date",
          options: ["x"],
          lower_bound: 1,
          upper_bound: 2,
        },
      ],
    }),
    SYMBOLS,
  );
  assertEquals(proposal?.fields, [{ name: "Visited", type: "date" }]);
});

Deno.test("drops a symbol outside the fixed set, keeping the rest of the proposal", () => {
  const proposal = sanitizeProposal(
    raw({ symbol: "https://example.com/cat.png" }),
    SYMBOLS,
  );
  assertEquals(proposal?.symbol, null);
  assertEquals(proposal?.name, "Ramen");
});

Deno.test("cuts a long Name back to the builder's 40 characters", () => {
  const proposal = sanitizeProposal(raw({ name: "x".repeat(55) }), SYMBOLS);
  assertEquals(proposal?.name, "x".repeat(40));
});

Deno.test("nothing usable -- no Name and no Fields -- is no proposal at all", () => {
  assertEquals(sanitizeProposal(raw({ name: " ", fields: [] }), SYMBOLS), null);
  assertEquals(sanitizeProposal("not an object", SYMBOLS), null);
  assertEquals(sanitizeProposal({}, SYMBOLS), null);
});

Deno.test("a proposal with Fields but no Name is still usable", () => {
  const proposal = sanitizeProposal(raw({ name: "" }), SYMBOLS);
  assertEquals(proposal?.name, "");
  assertEquals(proposal?.fields.length, 1);
});
