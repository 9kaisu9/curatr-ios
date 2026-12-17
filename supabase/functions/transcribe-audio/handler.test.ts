// deno-lint-ignore-file require-await -- fakeDeps's default no-ops satisfy an async interface
// (TranscribeDeps) with nothing to await; each test overrides only the fields it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import { handleTranscribeRequest, type TranscribeDeps } from "./handler.ts";

const VALID_BODY = { audio_base64: btoa("audio-bytes"), mime_type: "audio/mp4" };

function fakeDeps(overrides: Partial<TranscribeDeps> = {}): TranscribeDeps & {
  transcribeCalls: { audioBytes: Uint8Array; mimeType: string }[];
  savedTranscripts: { accountId: string; transcript: string }[];
  recordedListProposalsFor: string[];
} {
  const recordedListProposalsFor: string[] = [];
  const transcribeCalls: { audioBytes: Uint8Array; mimeType: string }[] = [];
  const savedTranscripts: { accountId: string; transcript: string }[] = [];
  return {
    getAccountId: async () => "account-1",
    getRemainingVoiceEntries: async () => 20,
    getListProposalsLeft: async () => ({ remaining: 10, limit: 10 }),
    recordListProposalTranscription: async (accountId) => {
      recordedListProposalsFor.push(accountId);
    },
    callTranscription: async (args) => {
      transcribeCalls.push(args);
      return { outcome: "success", transcript: "A cozy Italian place." };
    },
    saveTranscript: async (accountId, transcript) => {
      savedTranscripts.push({ accountId, transcript });
    },
    transcribeCalls,
    savedTranscripts,
    recordedListProposalsFor,
    ...overrides,
  };
}

function postRequest(body: unknown, authHeader = "Bearer token"): Request {
  return new Request("https://example.com/transcribe-audio", {
    method: "POST",
    headers: { Authorization: authHeader, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("rejects a non-POST request without touching any dependency", async () => {
  const deps = fakeDeps();
  const response = await handleTranscribeRequest(
    new Request("https://example.com/transcribe-audio", { method: "GET" }),
    deps,
  );
  assertEquals(response.status, 405);
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("rejects a request with no resolvable Account before reading the body", async () => {
  const deps = fakeDeps({ getAccountId: async () => null });
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 401);
  assertEquals((await response.json()).error, "unauthorized");
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("rejects a malformed JSON body", async () => {
  const deps = fakeDeps();
  const request = new Request("https://example.com/transcribe-audio", {
    method: "POST",
    headers: { Authorization: "Bearer token" },
    body: "not json",
  });
  const response = await handleTranscribeRequest(request, deps);
  assertEquals(response.status, 400);
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("rejects an invalid body without calling transcription", async () => {
  const deps = fakeDeps();
  const response = await handleTranscribeRequest(
    postRequest({ mime_type: "audio/mp4" }),
    deps,
  );
  assertEquals(response.status, 400);
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("rejects a request from an Account with no allowance left, without calling transcription", async () => {
  const deps = fakeDeps({ getRemainingVoiceEntries: async () => 0 });
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 402);
  assertEquals((await response.json()).error, "quota_exhausted");
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("returns the transcript on success", async () => {
  const deps = fakeDeps();
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).transcript, "A cozy Italian place.");
  assertEquals(deps.transcribeCalls.length, 1);
});

Deno.test("surfaces a transcription error as a 502", async () => {
  const deps = fakeDeps({
    callTranscription: async () => ({
      outcome: "error",
      message: "AssemblyAI upload failed",
    }),
  });
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 502);
  assertEquals((await response.json()).error, "transcription_failed");
});

Deno.test("persists a successful transcript against the calling Account", async () => {
  const deps = fakeDeps();
  await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(deps.savedTranscripts, [
    { accountId: "account-1", transcript: "A cozy Italian place." },
  ]);
});

Deno.test("persists no transcript when transcription fails", async () => {
  const deps = fakeDeps({
    callTranscription: async () => ({ outcome: "error", message: "boom" }),
  });
  await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(deps.savedTranscripts.length, 0);
});

Deno.test("persists no transcript for a refused request", async () => {
  const unauthorized = fakeDeps({ getAccountId: async () => null });
  await handleTranscribeRequest(postRequest(VALID_BODY), unauthorized);
  assertEquals(unauthorized.savedTranscripts.length, 0);

  const exhausted = fakeDeps({ getRemainingVoiceEntries: async () => 0 });
  await handleTranscribeRequest(postRequest(VALID_BODY), exhausted);
  assertEquals(exhausted.savedTranscripts.length, 0);

  const malformed = fakeDeps();
  await handleTranscribeRequest(postRequest({ mime_type: "audio/mp4" }), malformed);
  assertEquals(malformed.savedTranscripts.length, 0);
});

Deno.test("persists nothing when a success carries no actual speech", async () => {
  const deps = fakeDeps({
    callTranscription: async () => ({ outcome: "success", transcript: "   " }),
  });
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).transcript, "   ");
  assertEquals(deps.savedTranscripts.length, 0);
});

Deno.test("still returns the transcript when persisting it fails", async () => {
  const deps = fakeDeps({
    saveTranscript: () => Promise.reject(new Error("insert failed")),
  });
  const response = await handleTranscribeRequest(postRequest(VALID_BODY), deps);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).transcript, "A cozy Italian place.");
});

// Describe a List (#245): speaking a List's description is transcribed here too, but it is free,
// limited by the day's List Proposals instead, and its transcript is never kept.
const LIST_PROPOSAL_BODY = { ...VALID_BODY, purpose: "list_proposal" };

Deno.test("a List description is transcribed without a Voice Entry and never kept", async () => {
  const deps = fakeDeps({ getRemainingVoiceEntries: async () => 0 });
  const response = await handleTranscribeRequest(postRequest(LIST_PROPOSAL_BODY), deps);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).transcript, "A cozy Italian place.");
  assertEquals(deps.savedTranscripts.length, 0);
});

Deno.test("a List description past the day's List Proposals isn't transcribed", async () => {
  const deps = fakeDeps({ getListProposalsLeft: async () => ({ remaining: 0, limit: 10 }) });
  const response = await handleTranscribeRequest(postRequest(LIST_PROPOSAL_BODY), deps);
  assertEquals(response.status, 429);
  assertEquals(await response.json(), { error: "daily_limit_reached", limit: 10 });
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("an unknown purpose is rejected", async () => {
  const deps = fakeDeps();
  const response = await handleTranscribeRequest(postRequest({ ...VALID_BODY, purpose: "other" }), deps);
  assertEquals(response.status, 400);
  assertEquals(deps.transcribeCalls.length, 0);
});

Deno.test("a transcribed List description counts against the day's List Proposals", async () => {
  const deps = fakeDeps();
  await handleTranscribeRequest(postRequest(LIST_PROPOSAL_BODY), deps);
  assertEquals(deps.recordedListProposalsFor, ["account-1"]);
});

Deno.test("a failed transcription of a List description doesn't count, nor does a Voice Entry", async () => {
  const failing = fakeDeps({ callTranscription: async () => ({ outcome: "error", message: "boom" }) });
  await handleTranscribeRequest(postRequest(LIST_PROPOSAL_BODY), failing);
  assertEquals(failing.recordedListProposalsFor.length, 0);

  const voiceEntry = fakeDeps();
  await handleTranscribeRequest(postRequest(VALID_BODY), voiceEntry);
  assertEquals(voiceEntry.recordedListProposalsFor.length, 0);
});
