// Real `TranscribeDeps` auth/quota implementations backed by supabase-js. Mirrors
// extract-entry/supabase.ts's `getAccountId`/`getRemainingVoiceEntries` verbatim -- kept as its
// own copy rather than a cross-function import, since each Edge Function is deployed
// independently and isn't guaranteed to see a sibling function's source at build time. No
// `recordUsage` here: this function only reads the allowance to gate itself, it never decrements
// it (see handler.ts's own doc comment for why). `makeSaveTranscript` is this file's one write,
// and has no counterpart in extract-entry.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
import type { TranscribeDeps } from "./handler.ts";

export function makeGetAccountId(
  supabaseUrl: string,
  anonKey: string,
): TranscribeDeps["getAccountId"] {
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

export function makeSaveTranscript(
  admin: SupabaseClient,
): TranscribeDeps["saveTranscript"] {
  return async (accountId, transcript) => {
    // service_role, like every other write here: `voice_entry_transcript` carries no insert policy
    // at all. The only other way a row arrives is `save_offline_voice_entry_transcript`, for
    // transcripts the app's on-device fallback queued while offline (#98).
    const { error } = await admin
      .from("voice_entry_transcript")
      .insert({ account_id: accountId, transcript });
    if (error) {
      throw new Error(`failed to insert voice_entry_transcript: ${error.message}`);
    }
  };
}

export function makeGetRemainingVoiceEntries(
  admin: SupabaseClient,
): TranscribeDeps["getRemainingVoiceEntries"] {
  return async (accountId) => {
    const { data, error } = await admin
      .rpc("voice_entry_allowance", { p_account_id: accountId })
      .single();
    if (error || !data) {
      throw new Error(
        `failed to read voice_entry_allowance: ${error?.message ?? "no row"}`,
      );
    }
    return (data as { remaining: number }).remaining;
  };
}

export function makeGetListProposalsLeft(
  admin: SupabaseClient,
): TranscribeDeps["getListProposalsLeft"] {
  return async (accountId) => {
    const { data, error } = await admin
      .rpc("list_proposals_left", { p_account_id: accountId })
      .single();
    if (error || !data) {
      throw new Error(`failed to read list_proposals_left: ${error?.message ?? "no row"}`);
    }
    const row = data as { remaining: number; daily_limit: number };
    return { remaining: row.remaining, limit: row.daily_limit };
  };
}

export function makeRecordListProposalTranscription(
  admin: SupabaseClient,
): TranscribeDeps["recordListProposalTranscription"] {
  return async (accountId) => {
    const { error } = await admin.rpc("record_list_proposal_usage", {
      p_account_id: accountId,
      p_from_transcription: true,
    });
    if (error) {
      throw new Error(`failed to record list_proposal_usage: ${error.message}`);
    }
  };
}
