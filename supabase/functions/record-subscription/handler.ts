// The subscription Edge Function's request handling, independent of Deno.serve and supabase-js --
// every effect (auth, Apple's signature, the write) is a `deps` function, so the whole request is
// testable with fakes. `index.ts` wires the real implementations in, as extract-entry/index.ts does.
//
// The app posts what StoreKit 2 handed it: the transaction's JWS, and the subscription's renewal
// info JWS when it has one. Nothing in the body is believed unless Apple signed it, and nothing
// Apple signed buys anything for an Account but the one its `appAccountToken` names (#7: "how the
// server binds an Apple transaction to an Account without trusting the client").
//
// `environment` is recorded, not checked: a Sandbox transaction chains to Apple's root too, and
// Apple has a production server accept it, since App Review buys in Sandbox against the shipping
// build. Only a TestFlight or App Review tester can make one. An Xcode one never verifies outside
// a local `APP_STORE_ALLOW_XCODE` (jws.ts).
//
// Until App Store Server Notifications arrive (a follow-up to #92), the server hears only what the
// app posts: a lapse into billing grace when the app is opened during it, and a refund only while
// the app is running to see it.
import { SignedPayloadError } from "./jws.ts";

const BUNDLE_ID = "io.curatr.Curatr";
/** The one subscription group's products (#7): monthly and annual. */
const SUBSCRIPTION_PRODUCT_IDS = new Set([
  "io.curatr.Curatr.voiceEntry.monthly",
  "io.curatr.Curatr.voiceEntry.annual",
]);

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

export interface RecordSubscriptionDeps {
  /** Resolves the calling Account's id from the request's Authorization header, or `null` if it's
   * missing/invalid. Never throws. */
  getAccountId(authHeader: string | null): Promise<string | null>;
  /** The payload Apple signed, or a thrown `SignedPayloadError` for anything it didn't. */
  verifySignedPayload(jws: string): Promise<Record<string, unknown>>;
  /** Writes through `record_app_store_subscription`. */
  recordSubscription(record: SubscriptionRecord): Promise<void>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

function optionalDate(value: unknown): Date | null {
  return typeof value === "number" ? new Date(value) : null;
}

async function verified(
  deps: RecordSubscriptionDeps,
  jws: string,
): Promise<Record<string, unknown> | null> {
  try {
    return await deps.verifySignedPayload(jws);
  } catch (error) {
    if (error instanceof SignedPayloadError) return null;
    throw error;
  }
}

/** Handles one `POST /record-subscription` request end to end. */
export async function handleRecordSubscriptionRequest(
  req: Request,
  deps: RecordSubscriptionDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  const accountId = await deps.getAccountId(req.headers.get("Authorization"));
  if (accountId === null) {
    return jsonResponse(401, { error: "unauthorized" });
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return jsonResponse(400, { error: "invalid_request", message: "body must be valid JSON" });
  }
  const { signed_transaction: signedTransaction, signed_renewal_info: signedRenewalInfo } =
    (body ?? {}) as Record<string, unknown>;
  if (
    typeof signedTransaction !== "string" ||
    (signedRenewalInfo !== undefined && typeof signedRenewalInfo !== "string")
  ) {
    return jsonResponse(400, {
      error: "invalid_request",
      message: "signed_transaction must be a string, and signed_renewal_info one if present",
    });
  }

  const transaction = await verified(deps, signedTransaction);
  if (transaction === null) {
    return jsonResponse(400, { error: "invalid_signature" });
  }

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
    bundleId !== BUNDLE_ID ||
    typeof productId !== "string" || !SUBSCRIPTION_PRODUCT_IDS.has(productId) ||
    typeof originalTransactionId !== "string" ||
    typeof environment !== "string" ||
    typeof expiresDate !== "number" ||
    typeof signedDate !== "number"
  ) {
    return jsonResponse(400, { error: "not_a_subscription" });
  }

  // Swift's UUID prints upper case; Apple's payload, lower.
  if (typeof appAccountToken !== "string" || appAccountToken.toLowerCase() !== accountId.toLowerCase()) {
    return jsonResponse(403, { error: "account_mismatch" });
  }

  let gracePeriodExpiresAt: Date | null = null;
  let signedAt = new Date(signedDate);
  if (signedRenewalInfo !== undefined) {
    const renewalInfo = await verified(deps, signedRenewalInfo);
    if (renewalInfo === null) {
      return jsonResponse(400, { error: "invalid_signature" });
    }
    if (renewalInfo.originalTransactionId !== originalTransactionId) {
      return jsonResponse(400, { error: "renewal_info_mismatch" });
    }
    gracePeriodExpiresAt = optionalDate(renewalInfo.gracePeriodExpiresDate);
    const renewalSignedAt = optionalDate(renewalInfo.signedDate);
    if (renewalSignedAt && renewalSignedAt > signedAt) signedAt = renewalSignedAt;
  }

  await deps.recordSubscription({
    accountId,
    originalTransactionId,
    productId,
    environment,
    expiresAt: new Date(expiresDate),
    gracePeriodExpiresAt,
    revokedAt: optionalDate(transaction.revocationDate),
    signedAt,
  });

  return jsonResponse(200, { recorded: true });
}
