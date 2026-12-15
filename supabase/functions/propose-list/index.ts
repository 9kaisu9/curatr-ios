// Entry point: wires the real Supabase/Anthropic clients into `handleProposeRequest`. Everything
// with logic lives in the other files and their tests.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import Anthropic from "npm:@anthropic-ai/sdk@0.128.0";
import { handleProposeRequest } from "./handler.ts";
import { makeCallProposal } from "./claude.ts";
import {
  makeGetAccountId,
  makeGetProposalsLeft,
  makeRecordUsage,
} from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const admin = createClient(supabaseUrl, serviceRoleKey);
// Resolves ANTHROPIC_API_KEY from the environment, as extract-entry does.
const anthropic = new Anthropic();

Deno.serve((req) =>
  handleProposeRequest(req, {
    getAccountId: makeGetAccountId(supabaseUrl, anonKey),
    getProposalsLeft: makeGetProposalsLeft(admin),
    recordUsage: makeRecordUsage(admin),
    callProposal: makeCallProposal(anthropic),
  })
);
