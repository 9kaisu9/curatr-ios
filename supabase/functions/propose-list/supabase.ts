// Real `ProposeDeps` backed by supabase-js: `getAccountId` runs as the caller, with their own JWT;
// the rest as service_role, since `list_proposal_usage` and `app_config` are locked to it. Kept as
// this function's own copy rather than a sibling import, as transcribe-audio/supabase.ts explains.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
import type { ProposeDeps } from "./handler.ts";

export function makeGetAccountId(
  supabaseUrl: string,
  anonKey: string,
): ProposeDeps["getAccountId"] {
  return async (authHeader) => {
    if (!authHeader) return null;
    const client = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data, error } = await client.auth.getUser();
    if (error || !data.user) return null;
    return data.user.id;
  };
}

export function makeGetProposalsLeft(
  admin: SupabaseClient,
): ProposeDeps["getProposalsLeft"] {
  return async (accountId) => {
    const { data, error } = await admin
      .rpc("list_proposals_left", { p_account_id: accountId })
      .single();
    if (error || !data) {
      throw new Error(
        `failed to read list_proposals_left: ${error?.message ?? "no row"}`,
      );
    }
    const row = data as { remaining: number; daily_limit: number };
    return { remaining: row.remaining, limit: row.daily_limit };
  };
}

export function makeRecordUsage(
  admin: SupabaseClient,
): ProposeDeps["recordUsage"] {
  return async (accountId) => {
    // Takes up the count a transcription of this description already made, if there is one.
    const { error } = await admin.rpc("record_list_proposal_usage", {
      p_account_id: accountId,
      p_from_transcription: false,
    });
    if (error) {
      throw new Error(`failed to record list_proposal_usage: ${error.message}`);
    }
  };
}
