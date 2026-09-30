// Real `TranscribeDeps` auth/quota implementations backed by supabase-js. Mirrors
// extract-entry/supabase.ts's `getAccountId`/`getTrialGrant`/`countUsage` verbatim -- kept as its
// own copy rather than a cross-function import, since each Edge Function is deployed
// independently and isn't guaranteed to see a sibling function's source at build time. No
// `recordUsage` here: this function only reads the allowance to gate itself, it never decrements
// it (see handler.ts's own doc comment for why).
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

export function makeGetTrialGrant(
  admin: SupabaseClient,
): TranscribeDeps["getTrialGrant"] {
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
): TranscribeDeps["countUsage"] {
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
