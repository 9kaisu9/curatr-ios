// Real `AppStoreNotificationDeps` implementations backed by supabase-js, all as service_role: no
// Account calls this function, and `app_store_subscription` and `record_app_store_subscription`
// are closed to everyone else.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.117.2";
import { recordAppStoreSubscription } from "../_shared/app-store/subscription.ts";
import type { AppStoreNotificationDeps } from "./handler.ts";

export function makeFindAccountId(
  admin: SupabaseClient,
): AppStoreNotificationDeps["findAccountId"] {
  return async (originalTransactionId) => {
    const { data, error } = await admin
      .from("app_store_subscription")
      .select("account_id")
      .eq("original_transaction_id", originalTransactionId)
      .maybeSingle();
    if (error) {
      throw new Error(`failed to look up app_store_subscription: ${error.message}`);
    }
    return data?.account_id ?? null;
  };
}

export function makeRecordSubscription(
  admin: SupabaseClient,
): AppStoreNotificationDeps["recordSubscription"] {
  return (record) => recordAppStoreSubscription(admin, record);
}
