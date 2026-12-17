// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface with
// nothing to await; each test overrides only what it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import { handleProposeRequest, type ProposeDeps } from "./handler.ts";
import type { ProposalArgs } from "./types.ts";

const VALID_BODY = {
  description: "Ramen shops I've tried",
  symbols: ["fork.knife", "book"],
};

const MODEL_ANSWER = {
  name: "Ramen Shops",
  symbol: "fork.knife",
  description: "Every bowl, ranked",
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
    {
      name: "Queue (min)",
      type: "number",
      options: [],
      lower_bound: 60,
      upper_bound: 0,
    },
  ],
};

function fakeDeps(overrides: Partial<ProposeDeps> = {}): ProposeDeps & {
  recordedFor: string[];
  calls: ProposalArgs[];
} {
  const recordedFor: string[] = [];
  const calls: ProposalArgs[] = [];
  return {
    getAccountId: async () => "account-1",
    getProposalsLeft: async () => ({ remaining: 10, limit: 10 }),
    recordUsage: async (accountId) => {
      recordedFor.push(accountId);
    },
    callProposal: async (args) => {
      calls.push(args);
      return { outcome: "success", answer: MODEL_ANSWER };
    },
    recordedFor,
    calls,
    ...overrides,
  };
}

function post(body: unknown): Request {
  return new Request("https://example.com/propose-list", {
    method: "POST",
    headers: {
      Authorization: "Bearer token",
      "content-type": "application/json",
    },
    body: JSON.stringify(body),
  });
}

Deno.test("answers a description with a checked proposal and counts it", async () => {
  const deps = fakeDeps();
  const response = await handleProposeRequest(post(VALID_BODY), deps);
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    name: "Ramen Shops",
    symbol: "fork.knife",
    description: "Every bowl, ranked",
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
      {
        name: "Queue (min)",
        type: "number",
        options: [],
        lower_bound: null,
        upper_bound: null,
      },
    ],
  });
  assertEquals(deps.calls, [{
    description: "Ramen shops I've tried",
    symbols: ["fork.knife", "book"],
  }]);
  assertEquals(deps.recordedFor, ["account-1"]);
});

Deno.test("refuses the proposal past the day's limit, without calling the model", async () => {
  const deps = fakeDeps({
    getProposalsLeft: async () => ({ remaining: 0, limit: 10 }),
  });
  const response = await handleProposeRequest(post(VALID_BODY), deps);
  assertEquals(response.status, 429);
  assertEquals(await response.json(), {
    error: "daily_limit_reached",
    limit: 10,
  });
  assertEquals(deps.calls.length, 0);
  assertEquals(deps.recordedFor.length, 0);
});

Deno.test("the limit message carries whatever limit app_config holds", async () => {
  const deps = fakeDeps({
    getProposalsLeft: async () => ({ remaining: 0, limit: 3 }),
  });
  const response = await handleProposeRequest(post(VALID_BODY), deps);
  assertEquals((await response.json()).limit, 3);
});

Deno.test("an answer with nothing usable is a failure, and still counts against the day", async () => {
  const deps = fakeDeps({
    callProposal: async () => ({
      outcome: "success",
      answer: {
        ...MODEL_ANSWER,
        name: "",
        fields: [{
          name: "x",
          type: "emoji",
          options: [],
          lower_bound: null,
          upper_bound: null,
        }],
      },
    }),
  });
  const response = await handleProposeRequest(post(VALID_BODY), deps);
  assertEquals(response.status, 422);
  assertEquals((await response.json()).error, "nothing_usable");
  assertEquals(deps.recordedFor, ["account-1"]);
});

Deno.test("a refusal or a failed model call is a failure", async () => {
  for (
    const result of [{ outcome: "refused" as const }, {
      outcome: "error" as const,
      message: "boom",
    }]
  ) {
    const deps = fakeDeps({ callProposal: async () => result });
    const response = await handleProposeRequest(post(VALID_BODY), deps);
    assertEquals(response.status, 502);
  }
});

Deno.test("rejects a missing Account before anything else", async () => {
  const deps = fakeDeps({ getAccountId: async () => null });
  const response = await handleProposeRequest(post(VALID_BODY), deps);
  assertEquals(response.status, 401);
  assertEquals(deps.calls.length, 0);
});

Deno.test("rejects a blank, oversized or malformed request without spending a proposal", async () => {
  for (
    const body of [
      { ...VALID_BODY, description: "   " },
      { ...VALID_BODY, description: "x".repeat(2001) },
      { ...VALID_BODY, symbols: "fork.knife" },
      { ...VALID_BODY, symbols: [] },
      { description: "Ramen" },
    ]
  ) {
    const deps = fakeDeps();
    const response = await handleProposeRequest(post(body), deps);
    assertEquals(response.status, 400, JSON.stringify(body));
    assertEquals(deps.calls.length, 0);
    assertEquals(deps.recordedFor.length, 0);
  }
});

Deno.test("rejects anything but POST", async () => {
  const response = await handleProposeRequest(
    new Request("https://example.com/propose-list", { method: "GET" }),
    fakeDeps(),
  );
  assertEquals(response.status, 405);
});
