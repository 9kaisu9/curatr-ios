// Shared shapes for the transcription Edge Function.

/**
 * The outcome of one transcription attempt, independent of how it was produced -- the boundary
 * `handler.ts` is written against, so it never needs to know about AssemblyAI's own response
 * shapes, mirroring `extract-entry/types.ts`'s `ExtractionResult`.
 */
export type TranscriptionResult =
  | { outcome: "success"; transcript: string }
  | { outcome: "error"; message: string };
