// deno-lint-ignore-file require-await -- fakeDeps's default no-ops satisfy an async interface
// (ExtractDeps) with nothing to await; each test overrides only the fields it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import { type ExtractDeps, handleExtractRequest } from "./handler.ts";
import type { ExtractionArgs, ExtractionResult } from "./types.ts";

const VALID_BODY = {
  transcript: "A cozy Italian place.",
  current_date: "2026-09-30",
  schema: { fields: [], rating_enabled: false },
};

function fakeDeps(overrides: Partial<ExtractDeps> = {}): ExtractDeps & {
  recordedUsageFor: string[];
  extractCalls: ExtractionArgs[];
} {
  const recordedUsageFor: string[] = [];
  const extractCalls: ExtractionArgs[] = [];
  return {
    getAccountId: async () => "account-1",
    getRemainingVoiceEntries: async () => 20,
    recordUsage: async (accountId: string) => {
      recordedUsageFor.push(accountId);
    },
    callExtraction: async (args) => {
      extractCalls.push(args);
      return {
        outcome: "success",
        name: "Trattoria Roma",
        rating: null,
        place: null,
        favorite: false,
        fieldValues: {},
      };
    },
    recordedUsageFor,
    extractCalls,
    ...overrides,
  };
}

function postRequest(body: unknown, authHeader = "Bearer token"): Request {
  return new Request("https://example.com/extract-entry", {
    method: "POST",
    headers: { Authorization: authHeader, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("rejects a non-POST request without touching any dependency", async () => {
  const deps = fakeDeps();
  const response = await handleExtractRequest(
    new Request("https://example.com/extract-entry", { method: "GET" }),
    deps,
  );
  assertEquals(response.status, 405);
  assertEquals(deps.extractCalls.length, 0);
});

Deno.test("rejects a request with no resolvable Account before reading the body", async () => {
  const deps = fakeDeps({ getAccountId: async () => null });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 401);
  assertEquals((await response.json()).error, "unauthorized");
  assertEquals(deps.extractCalls.length, 0);
});

Deno.test("rejects a non-JSON body as a 400, never reaching the quota check", async () => {
  const deps = fakeDeps();
  const request = new Request("https://example.com/extract-entry", {
    method: "POST",
    headers: { Authorization: "Bearer token" },
    body: "not json",
  });
  const response = await handleExtractRequest(request, deps);
  assertEquals(response.status, 400);
  assertEquals(deps.extractCalls.length, 0);
});

Deno.test("rejects a body that fails schema validation as a 400", async () => {
  const deps = fakeDeps();
  const response = await handleExtractRequest(
    postRequest({ transcript: "" }),
    deps,
  );
  assertEquals(response.status, 400);
  assertEquals(deps.extractCalls.length, 0);
});

Deno.test("an exhausted allowance returns 402 with no model call and no usage recorded", async () => {
  const deps = fakeDeps({
    getRemainingVoiceEntries: async () => 0,
  });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 402);
  assertEquals((await response.json()).error, "quota_exhausted");
  assertEquals(deps.extractCalls.length, 0);
  assertEquals(deps.recordedUsageFor.length, 0);
});

Deno.test("allowance remaining calls extraction and a successful proposal is returned as 200", async () => {
  const deps = fakeDeps({
    getRemainingVoiceEntries: async () => 1,
  });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 200);
  const body = await response.json();
  assertEquals(body.name, "Trattoria Roma");
  assertEquals(deps.extractCalls.length, 1);
  assertEquals(deps.extractCalls[0].currentDate, "2026-09-30");
});

Deno.test("a successful proposal's rating passes through to the response body", async () => {
  const deps = fakeDeps({
    callExtraction: async () => ({
      outcome: "success",
      name: null,
      rating: 8,
      place: null,
      favorite: false,
      fieldValues: {},
    }),
  });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  const body = await response.json();
  assertEquals(body.rating, 8);
});

Deno.test("a successful proposal's place phrase passes through to the response body", async () => {
  const deps = fakeDeps({
    callExtraction: async () => ({
      outcome: "success",
      name: null,
      rating: null,
      place: "Padella in Borough",
      favorite: false,
      fieldValues: {},
    }),
  });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals((await response.json()).place, "Padella in Borough");
});

Deno.test("a successful proposal's favorite passes through to the response body", async () => {
  const deps = fakeDeps({
    callExtraction: async () => ({
      outcome: "success",
      name: "Bao",
      rating: null,
      place: null,
      favorite: true,
      fieldValues: {},
    }),
  });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals((await response.json()).favorite, true);
});

Deno.test("a successful extraction records exactly one usage row for the calling Account", async () => {
  const deps = fakeDeps();
  await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(deps.recordedUsageFor, ["account-1"]);
});

Deno.test("a refused extraction returns 502 and records no usage", async () => {
  const result: ExtractionResult = { outcome: "refused" };
  const deps = fakeDeps({ callExtraction: async () => result });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 502);
  assertEquals((await response.json()).error, "extraction_refused");
  assertEquals(deps.recordedUsageFor.length, 0);
});

Deno.test("a genuine extraction failure returns 502 and records no usage", async () => {
  const result: ExtractionResult = {
    outcome: "error",
    message: "upstream timed out",
  };
  const deps = fakeDeps({ callExtraction: async () => result });
  const response = await handleExtractRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 502);
  assertEquals((await response.json()).error, "extraction_failed");
  assertEquals(deps.recordedUsageFor.length, 0);
});

Deno.test("one recording spends one Voice Entry in either Writing Style, and the style reaches the model call", async () => {
  for (const style of ["just_the_facts", "written_up"] as const) {
    const deps = fakeDeps();
    const response = await handleExtractRequest(
      postRequest({ ...VALID_BODY, writing_style: style }),
      deps,
    );
    assertEquals(response.status, 200);
    assertEquals(deps.recordedUsageFor, ["account-1"]);
    assertEquals(deps.extractCalls.map((call) => call.writingStyle), [style]);
  }
});

Deno.test("an unknown Writing Style is rejected before it can spend a Voice Entry or reach the model", async () => {
  const deps = fakeDeps();
  const response = await handleExtractRequest(
    postRequest({ ...VALID_BODY, writing_style: "food_critic" }),
    deps,
  );
  assertEquals(response.status, 400);
  assertEquals(deps.extractCalls.length, 0);
  assertEquals(deps.recordedUsageFor, []);
});
