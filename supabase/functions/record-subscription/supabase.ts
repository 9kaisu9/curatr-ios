// Real `RecordSubscriptionDeps` implementations backed by supabase-js. `getAccountId` mirrors
// extract-entry/supabase.ts's verbatim, kept as its own copy since each Edge Function deploys
// independently. The write runs as service_role: `record_app_store_subscription` is executable by
// nobody else, so no Account can record a subscription for itself.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
import { recordAppStoreSubscription } from "../_shared/app-store/subscription.ts";
import type { RecordSubscriptionDeps } from "./handler.ts";

export function makeGetAccountId(
  supabaseUrl: string,
  anonKey: string,
): RecordSubscriptionDeps["getAccountId"] {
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

export function makeRecordSubscription(
  admin: SupabaseClient,
): RecordSubscriptionDeps["recordSubscription"] {
  return (record) => recordAppStoreSubscription(admin, record);
}
