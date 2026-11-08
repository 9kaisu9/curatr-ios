// What a subscription's signed StoreKit payloads say, read the one way both of its sources need:
// the app posting what StoreKit handed it (record-subscription), and Apple's own server
// notifications (app-store-notifications). Each maps a transaction and its renewal info to the
// `SubscriptionRecord` `record_app_store_subscription` writes, so both keep the row identically.
//
// Nothing here decides which Account the record belongs to. The reading carries the transaction's
// `appAccountToken` and each caller binds it: record-subscription to the calling Account only,
// notifications to the token or, without one, to whichever Account already holds the subscription.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.117.2";
import { SignedPayloadError } from "./jws.ts";

const BUNDLE_ID = "io.curatr.Curatr";
/** The one subscription group's products (#7): monthly and annual. */
const SUBSCRIPTION_PRODUCT_IDS = new Set([
  "io.curatr.Curatr.subscription.monthly",
  "io.curatr.Curatr.subscription.annual",
]);

export function isOurBundle(bundleId: unknown): boolean {
  return bundleId === BUNDLE_ID;
}

export interface SubscriptionRecord {
  accountId: string;
  originalTransactionId: string;
  productId: string;
  environment: string;
  expiresAt: Date;
  gracePeriodExpiresAt: Date | null;
  revokedAt: Date | null;
  /** The newer of the two signatures, so an older post can't overwrite a newer one. */
  signedAt: Date;
}

/** The payload Apple signed, or a thrown `SignedPayloadError` for anything it didn't. */
export type VerifySignedPayload = (jws: string) => Promise<Record<string, unknown>>;

/** A verified subscription, short only of the Account it is bound to. */
export interface Subscription extends Omit<SubscriptionRecord, "accountId"> {
  /** Lower case, as Account ids are: Swift's UUID prints upper case, Apple's payload lower. */
  appAccountToken: string | null;
}

export type SubscriptionReading =
  | { subscription: Subscription }
  | { error: "invalid_signature" | "not_a_subscription" | "renewal_info_mismatch" };

/** Apple's payload, or `null` if Apple didn't sign it. Anything but a `SignedPayloadError` is our
 * own failure, and propagates. */
export async function verified(
  verify: VerifySignedPayload,
  jws: string,
): Promise<Record<string, unknown> | null> {
  try {
    return await verify(jws);
  } catch (error) {
    if (error instanceof SignedPayloadError) return null;
    throw error;
  }
}

function optionalDate(value: unknown): Date | null {
  return typeof value === "number" ? new Date(value) : null;
}

/** Verifies a transaction JWS, and its renewal info JWS if given, and reads the subscription they
 * describe: its expiry, Apple's billing grace period from the renewal info, its revocation (a
 * refund or a revoked Family Sharing grant), and the newest of the two signatures. */
export async function readSubscription(
  verify: VerifySignedPayload,
  signedTransaction: string,
  signedRenewalInfo?: string,
): Promise<SubscriptionReading> {
  const transaction = await verified(verify, signedTransaction);
  if (transaction === null) return { error: "invalid_signature" };

  const {
    bundleId,
    productId,
    originalTransactionId,
    environment,
    expiresDate,
    signedDate,
    appAccountToken,
  } = transaction;
  if (
    !isOurBundle(bundleId) ||
    typeof productId !== "string" || !SUBSCRIPTION_PRODUCT_IDS.has(productId) ||
    typeof originalTransactionId !== "string" ||
    typeof environment !== "string" ||
    typeof expiresDate !== "number" ||
    typeof signedDate !== "number"
  ) {
    return { error: "not_a_subscription" };
  }

  let gracePeriodExpiresAt: Date | null = null;
  let signedAt = new Date(signedDate);
  if (signedRenewalInfo !== undefined) {
    const renewalInfo = await verified(verify, signedRenewalInfo);
    if (renewalInfo === null) return { error: "invalid_signature" };
    if (renewalInfo.originalTransactionId !== originalTransactionId) {
      return { error: "renewal_info_mismatch" };
    }
    gracePeriodExpiresAt = optionalDate(renewalInfo.gracePeriodExpiresDate);
    const renewalSignedAt = optionalDate(renewalInfo.signedDate);
    if (renewalSignedAt && renewalSignedAt > signedAt) signedAt = renewalSignedAt;
  }

  return {
    subscription: {
      appAccountToken: typeof appAccountToken === "string" ? appAccountToken.toLowerCase() : null,
      originalTransactionId,
      productId,
      environment,
      expiresAt: new Date(expiresDate),
      gracePeriodExpiresAt,
      revokedAt: optionalDate(transaction.revocationDate),
      signedAt,
    },
  };
}

/** Thrown when the record names an Account that no longer exists. */
export class NoSuchAccountError extends Error {}

/** Writes through `record_app_store_subscription`, which only service_role may call, so `admin`
 * must be a service_role client. The RPC keeps whichever record was signed last. */
export async function recordAppStoreSubscription(
  admin: SupabaseClient,
  record: SubscriptionRecord,
): Promise<void> {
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
  // 23503: the account_id foreign key, so no such auth.users row (#7's deleted Account, ADR-0007).
  if (error?.code === "23503") throw new NoSuchAccountError(error.message);
  if (error) {
    throw new Error(`failed to record app_store_subscription: ${error.message}`);
  }
}
