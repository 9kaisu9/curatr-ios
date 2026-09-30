import { assertEquals } from "jsr:@std/assert@1";
import { parseTranscribeRequestBody } from "./request.ts";

const VALID_AUDIO_BASE64 = btoa("not-real-audio-bytes");

function base64Of(byteLength: number): string {
  const bytes = new Uint8Array(byteLength);
  const chunkSize = 0x8000; // String.fromCharCode's spread argument limit.
  let binary = "";
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

Deno.test("parseTranscribeRequestBody accepts a supported mime type and valid base64", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: VALID_AUDIO_BASE64,
    mime_type: "audio/mp4",
  });
  assertEquals(result.ok, true);
  if (result.ok) {
    assertEquals(result.value.mimeType, "audio/mp4");
    assertEquals(result.value.audioBytes.length > 0, true);
  }
});

Deno.test("parseTranscribeRequestBody rejects a missing audio_base64", () => {
  const result = parseTranscribeRequestBody({ mime_type: "audio/mp4" });
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody rejects an empty audio_base64", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: "",
    mime_type: "audio/mp4",
  });
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody rejects invalid base64", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: "not valid base64 !!!",
    mime_type: "audio/mp4",
  });
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody rejects an unsupported mime type", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: VALID_AUDIO_BASE64,
    mime_type: "video/mp4",
  });
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody rejects a missing mime_type", () => {
  const result = parseTranscribeRequestBody({ audio_base64: VALID_AUDIO_BASE64 });
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody rejects a non-object body", () => {
  const result = parseTranscribeRequestBody("not an object");
  assertEquals(result.ok, false);
});

Deno.test("parseTranscribeRequestBody accepts audio right at the size ceiling", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: base64Of(15 * 1024 * 1024),
    mime_type: "audio/mp4",
  });
  assertEquals(result.ok, true);
});

Deno.test("parseTranscribeRequestBody rejects audio over the size ceiling", () => {
  const result = parseTranscribeRequestBody({
    audio_base64: base64Of(15 * 1024 * 1024 + 1),
    mime_type: "audio/mp4",
  });
  assertEquals(result.ok, false);
});
