// Entry point: wires the real Supabase/Anthropic clients into `handleExtractRequest` and serves
// them. Everything with actual logic (request validation, quota rules, schema/prompt building,
// response parsing) lives in the other files and is covered by their own tests -- this file is
// deliberately the thinnest possible glue, per #67 ("no client Swift wiring in this ticket";
// verified by calling the deployed function directly).
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import Anthropic from "npm:@anthropic-ai/sdk@0.128.0";
import { handleExtractRequest } from "./handler.ts";
import { makeCallExtraction } from "./claude.ts";
import {
  makeCountUsage,
  makeGetAccountId,
  makeGetTrialGrant,
  makeRecordUsage,
} from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

// service_role: the only client allowed to touch app_config/voice_entry_usage (see supabase.ts).
const admin = createClient(supabaseUrl, serviceRoleKey);

// Resolves ANTHROPIC_API_KEY from the environment -- set via `supabase secrets set`.
const anthropic = new Anthropic();

Deno.serve((req) =>
  handleExtractRequest(req, {
    getAccountId: makeGetAccountId(supabaseUrl, anonKey),
    getTrialGrant: makeGetTrialGrant(admin),
    countUsage: makeCountUsage(admin),
    recordUsage: makeRecordUsage(admin),
    callExtraction: makeCallExtraction(anthropic),
  })
);
