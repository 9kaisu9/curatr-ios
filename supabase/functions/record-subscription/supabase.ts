// Real `RecordSubscriptionDeps` implementations backed by supabase-js. `getAccountId` mirrors
// extract-entry/supabase.ts's verbatim, kept as its own copy since each Edge Function deploys
// independently. The write runs as service_role: `record_app_store_subscription` is executable by
// nobody else, so no Account can record a subscription for itself.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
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
  return async (record) => {
    const { error } = await admin.rpc("record_app_store_subscription", {
      p_account_id: record.accountId,
      p_original_transaction_id: record.originalTransactionId,
      p_product_id: record.productId,
      p_environment: record.environment,
      p_expires_at: record.expiresAt.toISOString(),
      p_grace_period_expires_at: record.gracePeriodExpiresAt?.toISOString() ?? null,
      p_revoked_at: record.revokedAt?.toISOString() ?? null,
      p_signed_at: record.signedAt.toISOString(),
    });
    if (error) {
      throw new Error(`failed to record app_store_subscription: ${error.message}`);
    }
  };
}
