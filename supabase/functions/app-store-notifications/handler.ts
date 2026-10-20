// App Store Server Notifications V2 (#114): Apple's own word on a subscription, posted whenever it
// renews, lapses into billing grace, expires, or is refunded or revoked -- whether or not the app
// ever runs again. Without it the server heard only what the app posted (record-subscription), so
// a refund went unseen while the app stayed closed, and a renewal until its next launch.
//
// Request handling independent of Deno.serve and supabase-js: every effect is a `deps` function,
// so the whole request is testable with fakes, as record-subscription/handler.ts is.
//
// Apple sends no JWT, so the function is public (`verify_jwt = false`); the signature is the
// authentication. The outer `signedPayload` and the transaction and renewal info nested in its
// `data` are each verified against Apple's root, and nothing unsigned is believed.
//
// It doesn't branch on `notificationType`. Any notification carrying transaction info is recorded
// through the same `readSubscription` record-subscription uses, and `record_app_store_subscription`
// keeps whichever was signed last, so a late or repeated delivery changes nothing. One function
// serves both the Sandbox and Production URLs; `environment` is recorded, as the app's posts are.
//
// Responses follow what Apple retries: 200 for anything handled or deliberately ignored (`TEST`,
// another app, a product outside the subscription group, renewal info for another subscription,
// no Account to bind), 400 for a payload that fails verification, and 500 only for our own failure, so Apple retries just those.
import {
  isOurBundle,
  NoSuchAccountError,
  readSubscription,
  type SubscriptionRecord,
  verified,
  type VerifySignedPayload,
} from "../_shared/app-store/subscription.ts";

export interface AppStoreNotificationDeps {
  verifySignedPayload: VerifySignedPayload;
  /** The Account whose `app_store_subscription` row holds this original transaction, if any. */
  findAccountId(originalTransactionId: string): Promise<string | null>;
  /** Writes through `record_app_store_subscription`; throws `NoSuchAccountError` if the Account
   * is gone. */
  recordSubscription(record: SubscriptionRecord): Promise<void>;
  log(message: string, details: Record<string, unknown>): void;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

const acknowledged = (reason: string) => jsonResponse(200, { recorded: false, reason });

/** Handles one notification `POST` end to end. */
export async function handleAppStoreNotificationRequest(
  req: Request,
  deps: AppStoreNotificationDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return jsonResponse(400, { error: "invalid_request", message: "body must be valid JSON" });
  }
  const { signedPayload } = (body ?? {}) as Record<string, unknown>;
  if (typeof signedPayload !== "string") {
    return jsonResponse(400, { error: "invalid_request", message: "signedPayload must be a string" });
  }

  const payload = await verified(deps.verifySignedPayload, signedPayload);
  if (payload === null) {
    return jsonResponse(400, { error: "invalid_signature" });
  }

  const { notificationType, notificationUUID } = payload;
  const data = (payload.data ?? {}) as Record<string, unknown>;
  const { signedTransactionInfo, signedRenewalInfo } = data;
  if (
    (signedTransactionInfo !== undefined && typeof signedTransactionInfo !== "string") ||
    (signedRenewalInfo !== undefined && typeof signedRenewalInfo !== "string")
  ) {
    return jsonResponse(400, {
      error: "invalid_request",
      message: "signedTransactionInfo and signedRenewalInfo must be strings if present",
    });
  }
  // `TEST`, and the summary notifications, carry no transaction.
  if (signedTransactionInfo === undefined) return acknowledged("no_transaction");
  if (!isOurBundle(data.bundleId)) return acknowledged("another_app");

  const reading = await readSubscription(
    deps.verifySignedPayload,
    signedTransactionInfo,
    signedRenewalInfo,
  );
  if ("error" in reading) {
    if (reading.error === "invalid_signature") return jsonResponse(400, { error: reading.error });
    // Apple signed both, so a retry would say the same: note it, and don't ask for one.
    deps.log("app store notification is not one to record; skipped", {
      notificationType,
      notificationUUID,
      reason: reading.error,
    });
    return acknowledged(reading.error);
  }
  const { appAccountToken, ...subscription } = reading.subscription;
  const context = {
    notificationType,
    notificationUUID,
    originalTransactionId: subscription.originalTransactionId,
  };

  try {
    // Without a token -- an offer code redeemed outside the app -- the subscription can only
    // belong to whoever already holds it.
    const accountId = appAccountToken ??
      await deps.findAccountId(subscription.originalTransactionId);
    if (accountId === null) {
      deps.log("app store notification names no Account; skipped", context);
      return acknowledged("no_account");
    }
    await deps.recordSubscription({ accountId, ...subscription });
  } catch (error) {
    // The Account was deleted, and its Entitlement with it (ADR-0007): nothing left to adjust.
    if (error instanceof NoSuchAccountError) {
      deps.log("app store notification's Account no longer exists; skipped", context);
      return acknowledged("no_account");
    }
    deps.log("app store notification failed to record", { ...context, error: String(error) });
    return jsonResponse(500, { error: "internal_error" });
  }

  return jsonResponse(200, { recorded: true });
}
