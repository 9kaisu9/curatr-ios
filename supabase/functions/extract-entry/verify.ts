// Manual verification for #67's acceptance criterion: "Verified with a fixed set of real or
// synthetic transcripts run directly against the deployed function, asserting response shape
// (not extraction accuracy)." This needs a real deployment and a real Anthropic API key behind
// it, so it can't run in CI or against the local stack -- it's a script for a human to run once
// `extract-entry` is deployed, not part of `deno test`. A fixture may also name what it expects of
// the Favorite mark, the one value checked for accuracy rather than shape.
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
import type { FieldSchema } from "./types.ts";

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

  const response = await fetch(functionUrl, {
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
    }),
  });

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
