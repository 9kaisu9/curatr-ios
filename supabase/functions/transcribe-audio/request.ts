// Validates the incoming HTTP request body -- `{ audio_base64, mime_type }` -- before any quota
// check or call to AssemblyAI is attempted, mirroring extract-entry/request.ts's own boundary: a
// malformed request should never spend a Voice Entry allowance or leave this server.
export type ParsedTranscribeRequest =
  | { ok: true; value: { audioBytes: Uint8Array; mimeType: string } }
  | { ok: false; message: string };

const ALLOWED_MIME_TYPES = [
  "audio/mp4",
  "audio/x-m4a",
  "audio/m4a",
  "audio/wav",
  "audio/mpeg",
];

/** Same order of magnitude as several minutes of AAC-encoded speech -- ample headroom for a
 * genuine Voice Entry recording, a firm ceiling against an oversized upload. */
const MAX_AUDIO_BYTES = 15 * 1024 * 1024;

export function parseTranscribeRequestBody(body: unknown): ParsedTranscribeRequest {
  if (typeof body !== "object" || body === null) {
    return { ok: false, message: "request body must be a JSON object" };
  }

  const { audio_base64, mime_type } = body as Record<string, unknown>;

  if (typeof audio_base64 !== "string" || audio_base64.length === 0) {
    return { ok: false, message: "audio_base64 must be a non-empty string" };
  }
  if (typeof mime_type !== "string" || !ALLOWED_MIME_TYPES.includes(mime_type)) {
    return {
      ok: false,
      message: `mime_type must be one of ${ALLOWED_MIME_TYPES.join(", ")}`,
    };
  }

  let audioBytes: Uint8Array;
  try {
    audioBytes = decodeBase64(audio_base64);
  } catch {
    return { ok: false, message: "audio_base64 must be valid base64" };
  }

  if (audioBytes.length === 0) {
    return { ok: false, message: "audio_base64 must decode to non-empty audio" };
  }
  if (audioBytes.length > MAX_AUDIO_BYTES) {
    return {
      ok: false,
      message: `audio exceeds the ${MAX_AUDIO_BYTES}-byte limit`,
    };
  }

  return { ok: true, value: { audioBytes, mimeType: mime_type } };
}

function decodeBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}
