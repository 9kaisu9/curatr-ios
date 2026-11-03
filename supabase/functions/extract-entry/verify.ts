// Manual verification for #67's acceptance criterion: "Verified with a fixed set of real or
// synthetic transcripts run directly against the deployed function, asserting response shape
// (not extraction accuracy)." This needs a real deployment and a real Anthropic API key behind
// it, so it can't run in CI or against the local stack -- it's a script for a human to run once
// `extract-entry` is deployed, not part of `deno test`. A fixture may also name what it expects of
// the Favorite mark, the one value checked for accuracy rather than shape. Writing Style's fixtures
// (#244) go further: what Written up may do to a Text value can only be judged on real output, so
// they check its words, and that nothing with a right answer differs between the two styles.
//
// Usage (from this directory):
//   FUNCTION_URL=https://<project-ref>.supabase.co/functions/v1/extract-entry \
//   ACCESS_TOKEN=<a real signed-in Account's JWT> \
//   deno run --allow-net --allow-env --allow-read verify.ts
//
// A local ACCESS_TOKEN can be minted against `supabase start` with:
//   curl -s http://127.0.0.1:54321/auth/v1/signup \
//     -H "apikey: <ANON_KEY from `supabase status`>" -H "Content-Type: application/json" \
//     -d '{"email":"verify@example.com","password":"password123"}' | jq -r .access_token
// (pair with FUNCTION_URL=http://127.0.0.1:54321/functions/v1/extract-entry and a real
// ANTHROPIC_API_KEY set via `supabase secrets set` before `supabase functions serve`.)
import { buildExtractionJsonSchema } from "./schema.ts";
import type { FieldSchema, FilledValue, WritingStyle } from "./types.ts";

/** The wire shape a fixture's `schema` is sent as -- snake_case, matching `request.ts`'s actual
 * HTTP contract, not `types.ts`'s internal camelCase `ListSchema` (what `parseExtractRequestBody`
 * turns this into server-side). Fixtures go over real HTTP in `verifyFixture`, so they must match
 * the wire contract exactly, not the server's internal shape. */
interface FixtureSchema {
  fields: FieldSchema[];
  rating_enabled: boolean;
  places_enabled?: boolean;
}

interface Fixture {
  description: string;
  transcript: string;
  schema: FixtureSchema;
  /** Whether the speaker called the Entry a favourite. Checked when given, since proposing the mark
   * only when it was said, never from enthusiasm, is the rule (#192) -- not just a shape. */
  expected_favorite?: boolean;
  /** Sent as is; absent is what an app build from before Writing Style sends. */
  writing_style?: WritingStyle;
  already_filled?: FilledValue[];
  /** What a Text value's words must be, by Field id. */
  text_checks?: Record<string, TextCheck>;
  /** Also runs the transcript on Just the facts, and every value but Text must come back the same. */
  same_in_both_styles?: boolean;
}

interface TextCheck {
  /** The value must come back null. */
  is_null?: boolean;
  /** Case-insensitive patterns the value must match: what was said, kept. */
  matches?: string[];
  /** Case-insensitive patterns it must not: what would be made up, or left over. */
  not_matches?: string[];
  /** A short answer stays short. */
  max_words?: number;
}

function textCheckProblems(id: string, check: TextCheck, value: unknown): string[] {
  if (check.is_null) {
    return value === null ? [] : [`${id}: expected null, got ${JSON.stringify(value)}`];
  }
  if (typeof value !== "string") {
    return [`${id}: expected text, got ${JSON.stringify(value)}`];
  }
  const problems: string[] = [];
  for (const pattern of check.matches ?? []) {
    if (!new RegExp(pattern, "i").test(value)) {
      problems.push(`${id}: lost /${pattern}/ in ${JSON.stringify(value)}`);
    }
  }
  for (const pattern of check.not_matches ?? []) {
    if (new RegExp(pattern, "i").test(value)) {
      problems.push(`${id}: has /${pattern}/ in ${JSON.stringify(value)}`);
    }
  }
  const words = value.trim().split(/\s+/).length;
  if (check.max_words !== undefined && words > check.max_words) {
    problems.push(`${id}: ${words} words, expected at most ${check.max_words}, in ${JSON.stringify(value)}`);
  }
  return problems;
}

/** Everything in a response with a right answer, for comparing the two styles. */
// deno-lint-ignore no-explicit-any -- a response body, checked for shape before it gets here.
function strictValues(fixture: Fixture, body: Record<string, any>): string {
  const fields = fixture.schema.fields
    .filter((field) => field.type !== "text" && field.type !== "photo")
    .map((field) => [field.id, body.field_values[field.id]]);
  return JSON.stringify({
    name: body.name,
    rating: body.rating,
    place: body.place,
    favorite: body.favorite,
    fields,
  });
}

function postFixture(
  functionUrl: string,
  accessToken: string,
  fixture: Fixture,
  writingStyle: WritingStyle | undefined,
): Promise<Response> {
  return fetch(functionUrl, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify({
      transcript: fixture.transcript,
      // Computed at run time, not stored in the fixture -- a hardcoded date would go stale, and
      // relative-date fixtures ("yesterday") need this to actually be today.
      current_date: new Date().toISOString().slice(0, 10),
      schema: fixture.schema,
      already_filled: fixture.already_filled,
      writing_style: writingStyle,
    }),
  });
}

function typeError(field: FieldSchema, value: unknown): string | null {
  if (value === null) return null;
  switch (field.type) {
    case "text":
      return typeof value === "string"
        ? null
        : `expected string or null, got ${typeof value}`;
    case "number":
      return typeof value === "number"
        ? null
        : `expected number or null, got ${typeof value}`;
    case "date":
      return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value)
        ? null
        : `expected an ISO date string or null, got ${JSON.stringify(value)}`;
    case "boolean":
      return typeof value === "boolean"
        ? null
        : `expected boolean or null, got ${typeof value}`;
    case "single_select":
      return typeof value === "string" && (field.options ?? []).includes(value)
        ? null
        : `expected one of ${JSON.stringify(field.options)} or null, got ${
          JSON.stringify(value)
        }`;
    case "multi_select":
      return Array.isArray(value) &&
          value.every((v) =>
            typeof v === "string" && (field.options ?? []).includes(v)
          )
        ? null
        : `expected an array of ${JSON.stringify(field.options)} or null, got ${
          JSON.stringify(value)
        }`;
    case "photo":
      return "Photo Fields must not appear in field_values at all";
  }
}

async function verifyFixture(
  functionUrl: string,
  accessToken: string,
  fixture: Fixture,
): Promise<string[]> {
  const problems: string[] = [];
  const { fieldIds } = buildExtractionJsonSchema({
    fields: fixture.schema.fields,
    ratingEnabled: fixture.schema.rating_enabled,
    placesEnabled: fixture.schema.places_enabled ?? false,
  });

  const response = await postFixture(functionUrl, accessToken, fixture, fixture.writing_style);

  if (response.status !== 200) {
    problems.push(
      `expected HTTP 200, got ${response.status}: ${await response.text()}`,
    );
    return problems;
  }

  const body = await response.json();

  if (body.name !== null && typeof body.name !== "string") {
    problems.push(
      `name: expected string or null, got ${JSON.stringify(body.name)}`,
    );
  }

  if (
    fixture.schema.rating_enabled &&
    body.rating !== null && typeof body.rating !== "number"
  ) {
    problems.push(
      `rating: expected number or null, got ${JSON.stringify(body.rating)}`,
    );
  }
  if (!fixture.schema.rating_enabled && body.rating !== null) {
    problems.push(
      `rating: Rating is off for this List, expected null, got ${
        JSON.stringify(body.rating)
      }`,
    );
  }

  if (
    fixture.schema.places_enabled &&
    body.place !== null && typeof body.place !== "string"
  ) {
    problems.push(
      `place: expected string or null, got ${JSON.stringify(body.place)}`,
    );
  }
  if (!fixture.schema.places_enabled && body.place !== null) {
    problems.push(
      `place: Places are off for this List, expected null, got ${
        JSON.stringify(body.place)
      }`,
    );
  }

  if (typeof body.favorite !== "boolean") {
    problems.push(
      `favorite: expected a boolean, got ${JSON.stringify(body.favorite)}`,
    );
  } else if (
    fixture.expected_favorite !== undefined &&
    body.favorite !== fixture.expected_favorite
  ) {
    problems.push(
      `favorite: expected ${fixture.expected_favorite}, got ${body.favorite}`,
    );
  }

  if (typeof body.field_values !== "object" || body.field_values === null) {
    problems.push(
      `field_values: expected an object, got ${
        JSON.stringify(body.field_values)
      }`,
    );
    return problems;
  }

  const actualKeys = Object.keys(body.field_values).sort();
  const expectedKeys = [...fieldIds].sort();
  if (JSON.stringify(actualKeys) !== JSON.stringify(expectedKeys)) {
    problems.push(
      `field_values keys: expected exactly ${
        JSON.stringify(expectedKeys)
      }, got ${JSON.stringify(actualKeys)}`,
    );
  }

  for (const field of fixture.schema.fields) {
    if (field.type === "photo") continue;
    const error = typeError(field, body.field_values[field.id]);
    if (error) {
      problems.push(`field_values.${field.id} (${field.name}): ${error}`);
    }
  }

  for (const [id, check] of Object.entries(fixture.text_checks ?? {})) {
    problems.push(...textCheckProblems(id, check, body.field_values[id]));
  }

  if (fixture.same_in_both_styles) {
    const facts = await postFixture(functionUrl, accessToken, fixture, "just_the_facts");
    if (facts.status !== 200) {
      problems.push(`Just the facts: expected HTTP 200, got ${facts.status}`);
    } else {
      const expected = strictValues(fixture, await facts.json());
      const actual = strictValues(fixture, body);
      if (actual !== expected) {
        problems.push(`differs between styles: ${actual} against Just the facts' ${expected}`);
      }
    }
  }

  return problems;
}

async function main() {
  const functionUrl = Deno.env.get("FUNCTION_URL");
  const accessToken = Deno.env.get("ACCESS_TOKEN");
  if (!functionUrl || !accessToken) {
    console.error(
      "FUNCTION_URL and ACCESS_TOKEN must both be set -- see this file's header.",
    );
    Deno.exit(2);
  }

  const fixtures: Fixture[] = JSON.parse(
    await Deno.readTextFile("./fixtures.json"),
  );
  let failures = 0;

  for (const fixture of fixtures) {
    const problems = await verifyFixture(functionUrl, accessToken, fixture);
    if (problems.length === 0) {
      console.log(`ok   -- ${fixture.description}`);
    } else {
      failures++;
      console.log(`FAIL -- ${fixture.description}`);
      for (const problem of problems) console.log(`       ${problem}`);
    }
  }

  console.log(
    `\n${fixtures.length - failures}/${fixtures.length} fixtures passed.`,
  );
  Deno.exit(failures === 0 ? 0 : 1);
}

if (import.meta.main) {
  await main();
}
