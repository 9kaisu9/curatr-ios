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
// The app is one of two sources: Apple's server notifications (app-store-notifications) keep the
// same row current while the app is closed. Both read the payloads through the shared
// `readSubscription`, and the RPC keeps whichever was signed last.
import {
  readSubscription,
  type SubscriptionRecord,
  type VerifySignedPayload,
} from "../_shared/app-store/subscription.ts";

export type { SubscriptionRecord };

export interface RecordSubscriptionDeps {
  /** Resolves the calling Account's id from the request's Authorization header, or `null` if it's
   * missing/invalid. Never throws. */
  getAccountId(authHeader: string | null): Promise<string | null>;
  verifySignedPayload: VerifySignedPayload;
  /** Writes through `record_app_store_subscription`. */
  recordSubscription(record: SubscriptionRecord): Promise<void>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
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

  const reading = await readSubscription(
    deps.verifySignedPayload,
    signedTransaction,
    signedRenewalInfo,
  );
  if ("error" in reading) {
    return jsonResponse(400, { error: reading.error });
  }
  const { appAccountToken, ...subscription } = reading.subscription;

  // Swift's UUID prints upper case; Apple's payload, lower.
  if (appAccountToken === null || appAccountToken.toLowerCase() !== accountId.toLowerCase()) {
    return jsonResponse(403, { error: "account_mismatch" });
  }

  await deps.recordSubscription({ accountId, ...subscription });

  return jsonResponse(200, { recorded: true });
}
