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

export function makeGetTrialGrant(
  admin: SupabaseClient,
): ExtractDeps["getTrialGrant"] {
  return async () => {
    const { data, error } = await admin
      .from("app_config")
      .select("voice_entry_trial_grant")
      .single();
    if (error || !data) {
      throw new Error(
        `failed to read voice_entry_trial_grant: ${error?.message ?? "no row"}`,
      );
    }
    return data.voice_entry_trial_grant as number;
  };
}

export function makeCountUsage(
  admin: SupabaseClient,
): ExtractDeps["countUsage"] {
  return async (accountId) => {
    const { count, error } = await admin
      .from("voice_entry_usage")
      .select("*", { count: "exact", head: true })
      .eq("account_id", accountId);
    if (error) {
      throw new Error(`failed to count voice_entry_usage: ${error.message}`);
    }
    return count ?? 0;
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
