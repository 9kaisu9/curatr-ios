// Real `ExtractDeps` implementations backed by supabase-js. Two different privilege levels, per
// app_config/voice_entry_usage's own "locked to service_role" convention
// (supabase/migrations/20260917162223_entry_cap_config_and_trigger.sql,
// .../20260929120100_voice_entry_allowance.sql): `getAccountId` runs as the *caller*, forwarding
// their own JWT, so it can never resolve an Account the request didn't actually authenticate as;
// everything else runs as service_role, since no Account ever reads or writes these tables
// directly -- only this Edge Function does.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
import type { ExtractDeps } from "./handler.ts";

export function makeGetAccountId(
  supabaseUrl: string,
  anonKey: string,
): ExtractDeps["getAccountId"] {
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

export function makeRecordUsage(
  admin: SupabaseClient,
): ExtractDeps["recordUsage"] {
  return async (accountId) => {
    const { error } = await admin.from("voice_entry_usage").insert({
      account_id: accountId,
    });
    if (error) {
      throw new Error(`failed to record voice_entry_usage: ${error.message}`);
    }
  };
}

export function makeGetRemainingVoiceEntries(
  admin: SupabaseClient,
): ExtractDeps["getRemainingVoiceEntries"] {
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
