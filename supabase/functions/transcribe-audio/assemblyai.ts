// The real calls to AssemblyAI's async transcription API: upload -> submit -> poll -> fetch ->
// delete. Deliberately thin and untested by unit tests (it's a live network call against a real
// service) -- request.ts carries every piece of logic worth testing in isolation; this file only
// wires it to AssemblyAI's HTTP API, mirroring extract-entry/claude.ts's own boundary.
import type { TranscriptionResult } from "./types.ts";

const API_BASE = "https://api.assemblyai.com/v2";
const POLL_INTERVAL_MS = 1000;
/** A Voice Entry recording is at most a few minutes; this is generous headroom against queueing
 * delay without hanging the request indefinitely on a stuck job. */
const MAX_POLL_ATTEMPTS = 60;

export function makeCallTranscription(
  apiKey: string,
): (
  args: { audioBytes: Uint8Array; mimeType: string },
) => Promise<TranscriptionResult> {
  return async ({ audioBytes, mimeType }) => {
    let transcriptId: string | undefined;
    try {
      const uploadUrl = await uploadAudio(apiKey, audioBytes, mimeType);
      transcriptId = await submitTranscript(apiKey, uploadUrl);
      return await pollForCompletion(apiKey, transcriptId);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return { outcome: "error", message };
    } finally {
      // The recording itself is never retained (CONTEXT.md's Voice Entry section) -- only the
      // transcript survives, and only inside Curatr's own database. Deleting AssemblyAI's own
      // transcript record (which also drops its copy of the uploaded audio, per their docs) once
      // we have the text back keeps a copy of the recording from sitting in a third party's
      // account indefinitely.
      //
      // Known gap: if `uploadAudio` succeeds but `submitTranscript` then throws, `transcriptId` is
      // never set, so there is nothing to call this delete against -- AssemblyAI exposes no
      // "delete a bare upload by URL" endpoint, only "delete a transcript" (which also drops its
      // audio). That uploaded file is left to whatever automatic (non-permanent) handling
      // AssemblyAI gives an upload nobody ever submitted for transcription. The failure window is
      // as small as this function can make it -- `submitTranscript` is the very next call after
      // `uploadAudio`, nothing else runs between them -- but it isn't zero.
      if (transcriptId) await deleteTranscript(apiKey, transcriptId);
    }
  };
}

async function uploadAudio(
  apiKey: string,
  audioBytes: Uint8Array,
  mimeType: string,
): Promise<string> {
  const response = await fetch(`${API_BASE}/upload`, {
    method: "POST",
    headers: { authorization: apiKey, "content-type": mimeType },
    // `audioBytes` is always backed by a plain ArrayBuffer (it comes from `new Uint8Array(n)` in
    // request.ts's `decodeBase64`, never from a SharedArrayBuffer view) -- the cast only narrows
    // TypeScript's overly general `Uint8Array<ArrayBufferLike>` inference to what Blob's typings want.
    body: new Blob([audioBytes as Uint8Array<ArrayBuffer>]),
  });
  if (!response.ok) {
    throw new Error(`AssemblyAI upload failed: HTTP ${response.status}`);
  }
  const body = await response.json();
  return body.upload_url as string;
}

async function submitTranscript(
  apiKey: string,
  audioUrl: string,
): Promise<string> {
  const response = await fetch(`${API_BASE}/transcript`, {
    method: "POST",
    headers: { authorization: apiKey, "content-type": "application/json" },
    // `language_detection` rather than a fixed locale: Voice Entry has no notion of the speaker's
    // language today (unlike the on-device fallback, which reads it from the device's own
    // locale), and AssemblyAI's Universal-2 model supports 99+ languages, per the research this
    // choice was based on.
    body: JSON.stringify({ audio_url: audioUrl, language_detection: true }),
  });
  if (!response.ok) {
    throw new Error(`AssemblyAI transcript submission failed: HTTP ${response.status}`);
  }
  const body = await response.json();
  return body.id as string;
}

async function pollForCompletion(
  apiKey: string,
  transcriptId: string,
): Promise<TranscriptionResult> {
  for (let attempt = 0; attempt < MAX_POLL_ATTEMPTS; attempt++) {
    const response = await fetch(`${API_BASE}/transcript/${transcriptId}`, {
      headers: { authorization: apiKey },
    });
    if (!response.ok) {
      throw new Error(`AssemblyAI transcript poll failed: HTTP ${response.status}`);
    }
    const body = await response.json();
    if (body.status === "completed") {
      return { outcome: "success", transcript: (body.text as string | null) ?? "" };
    }
    if (body.status === "error") {
      throw new Error(`AssemblyAI transcription error: ${body.error}`);
    }
    await new Promise((resolve) => setTimeout(resolve, POLL_INTERVAL_MS));
  }
  throw new Error("AssemblyAI transcription timed out");
}

async function deleteTranscript(apiKey: string, transcriptId: string): Promise<void> {
  try {
    await fetch(`${API_BASE}/transcript/${transcriptId}`, {
      method: "DELETE",
      headers: { authorization: apiKey },
    });
  } catch {
    // Best-effort cleanup -- a failed delete here shouldn't turn an otherwise-successful
    // transcription into an error response to the client.
  }
}
