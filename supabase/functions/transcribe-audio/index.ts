// Entry point: wires the real Supabase client and AssemblyAI key into `handleTranscribeRequest`
// and serves it. Everything with actual logic lives in the other files and is covered by their own
// tests -- this file is deliberately the thinnest possible glue, mirroring extract-entry/index.ts.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { handleTranscribeRequest } from "./handler.ts";
import { makeCallTranscription } from "./assemblyai.ts";
import {
  makeGetAccountId,
  makeGetListProposalsLeft,
  makeRecordListProposalTranscription,
  makeGetRemainingVoiceEntries,
  makeSaveTranscript,
} from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

// service_role: the only client allowed to touch app_config/voice_entry_usage/
// voice_entry_transcript directly (see
// extract-entry/supabase.ts's own comment on the same convention).
const admin = createClient(supabaseUrl, serviceRoleKey);

// Resolves ASSEMBLYAI_API_KEY from the environment -- set via `supabase secrets set`.
const assemblyAiApiKey = Deno.env.get("ASSEMBLYAI_API_KEY")!;

Deno.serve((req) =>
  handleTranscribeRequest(req, {
    getAccountId: makeGetAccountId(supabaseUrl, anonKey),
    getRemainingVoiceEntries: makeGetRemainingVoiceEntries(admin),
    getListProposalsLeft: makeGetListProposalsLeft(admin),
    recordListProposalTranscription: makeRecordListProposalTranscription(admin),
    callTranscription: makeCallTranscription(assemblyAiApiKey),
    saveTranscript: makeSaveTranscript(admin),
  })
);
