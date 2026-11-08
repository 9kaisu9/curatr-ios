// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (AppStoreNotificationDeps) with nothing to await; each test overrides only what it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import {
  type AppStoreNotificationDeps,
  handleAppStoreNotificationRequest,
} from "./handler.ts";
import { SignedPayloadError } from "../_shared/app-store/jws.ts";
import { NoSuchAccountError, type SubscriptionRecord } from "../_shared/app-store/subscription.ts";

const ACCOUNT = "5b1f2c3d-0000-4000-8000-0000000000aa";
const HOLDER = "5b1f2c3d-0000-4000-8000-0000000000bb";
const ORIGINAL_TRANSACTION_ID = "2000000000000001";
const DAY = 86_400_000;
const EXPIRES = Date.UTC(2026, 10, 12);
const SIGNED = Date.UTC(2026, 9, 12);

// Fixtures shaped like what App Store Server Notifications V2 sends: the outer payload, and the
// transaction and renewal info nested inside its `data` as JWS of their own.
const TRANSACTION = {
  bundleId: "io.curatr.Curatr",
  productId: "io.curatr.Curatr.subscription.monthly",
  originalTransactionId: ORIGINAL_TRANSACTION_ID,
  appAccountToken: ACCOUNT,
  environment: "Sandbox",
  expiresDate: EXPIRES,
  signedDate: SIGNED,
};

const RENEWAL_INFO = {
  originalTransactionId: ORIGINAL_TRANSACTION_ID,
  autoRenewStatus: 1,
  signedDate: SIGNED,
};

function notification(
  notificationType: string,
  data: Record<string, unknown> = { signedTransactionInfo: "tx", signedRenewalInfo: "renewal" },
  subtype?: string,
) {
  return {
    notificationType,
    subtype,
    notificationUUID: crypto.randomUUID(),
    version: "2.0",
    signedDate: SIGNED,
    data: { bundleId: "io.curatr.Curatr", environment: "Sandbox", status: 1, ...data },
  };
}

/** The verifier is faked as a lookup: each "JWS" here is a key into the payloads Apple signed,
 * and anything else fails verification. */
function fakeDeps(
  signed: Record<string, Record<string, unknown>>,
  overrides: Partial<AppStoreNotificationDeps> = {},
): AppStoreNotificationDeps & { recorded: SubscriptionRecord[]; logged: string[] } {
  const recorded: SubscriptionRecord[] = [];
  const logged: string[] = [];
  return {
    verifySignedPayload: async (jws) => {
      const payload = signed[jws];
      if (!payload) throw new SignedPayloadError("not signed by Apple");
      return payload;
    },
    findAccountId: async () => null,
    recordSubscription: async (record) => {
      recorded.push(record);
    },
    log: (message) => {
      logged.push(message);
    },
    recorded,
    logged,
    ...overrides,
  };
}

function post(body: unknown): Request {
  return new Request("https://example.com/app-store-notifications", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

async function deliver(
  outer: Record<string, unknown>,
  signed: Record<string, Record<string, unknown>>,
  overrides: Partial<AppStoreNotificationDeps> = {},
) {
  const deps = fakeDeps({ notification: outer, ...signed }, overrides);
  const response = await handleAppStoreNotificationRequest(
    post({ signedPayload: "notification" }),
    deps,
  );
  return { response, deps };
}

Deno.test("DID_RENEW advances the subscription's expiry", async () => {
  const renewedTo = EXPIRES + 30 * DAY;
  const { response, deps } = await deliver(notification("DID_RENEW"), {
    tx: { ...TRANSACTION, expiresDate: renewedTo, signedDate: SIGNED + DAY },
    renewal: { ...RENEWAL_INFO, signedDate: SIGNED + DAY },
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded, [{
    accountId: ACCOUNT,
    originalTransactionId: ORIGINAL_TRANSACTION_ID,
    productId: "io.curatr.Curatr.subscription.monthly",
    environment: "Sandbox",
    expiresAt: new Date(renewedTo),
    gracePeriodExpiresAt: null,
    revokedAt: null,
    signedAt: new Date(SIGNED + DAY),
  }]);
});

Deno.test("DID_FAIL_TO_RENEW with grace records Apple's billing grace period", async () => {
  const graceEnds = EXPIRES + 16 * DAY;
  const { response, deps } = await deliver(notification("DID_FAIL_TO_RENEW", undefined, "GRACE_PERIOD"), {
    tx: TRANSACTION,
    renewal: { ...RENEWAL_INFO, gracePeriodExpiresDate: graceEnds, isInBillingRetryPeriod: true },
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded[0].gracePeriodExpiresAt, new Date(graceEnds));
});

Deno.test("EXPIRED records the expiry as it stands", async () => {
  const { response, deps } = await deliver(notification("EXPIRED", undefined, "VOLUNTARY"), {
    tx: TRANSACTION,
    renewal: { ...RENEWAL_INFO, autoRenewStatus: 0 },
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded[0].expiresAt, new Date(EXPIRES));
  assertEquals(deps.recorded[0].revokedAt, null);
});

Deno.test("REFUND and REVOKE record the subscription as revoked", async () => {
  for (const type of ["REFUND", "REVOKE"]) {
    const revokedAt = SIGNED + 5000;
    const { response, deps } = await deliver(notification(type), {
      tx: { ...TRANSACTION, revocationDate: revokedAt, revocationReason: 0 },
      renewal: RENEWAL_INFO,
    });
    assertEquals(response.status, 200);
    assertEquals(deps.recorded[0].revokedAt, new Date(revokedAt));
  }
});

Deno.test("a type it has no special case for goes the same way, transaction info alone too", async () => {
  const { response, deps } = await deliver(
    notification("GRACE_PERIOD_EXPIRED", { signedTransactionInfo: "tx" }),
    { tx: TRANSACTION },
  );
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 1);
  assertEquals(deps.recorded[0].gracePeriodExpiresAt, null);
});

Deno.test("an appAccountToken binds to its Account whatever the UUID's letter case", async () => {
  const { deps } = await deliver(notification("DID_RENEW"), {
    tx: { ...TRANSACTION, appAccountToken: ACCOUNT.toUpperCase() },
    renewal: RENEWAL_INFO,
  });
  assertEquals(deps.recorded[0].accountId, ACCOUNT);
});

Deno.test("without an appAccountToken, binds to the Account already holding the subscription", async () => {
  const asked: string[] = [];
  const { response, deps } = await deliver(
    notification("DID_RENEW"),
    { tx: { ...TRANSACTION, appAccountToken: undefined }, renewal: RENEWAL_INFO },
    {
      findAccountId: async (originalTransactionId) => {
        asked.push(originalTransactionId);
        return HOLDER;
      },
    },
  );
  assertEquals(response.status, 200);
  assertEquals(asked, [ORIGINAL_TRANSACTION_ID]);
  assertEquals(deps.recorded[0].accountId, HOLDER);
});

Deno.test("with no Account to bind to, acknowledges, logs and records nothing", async () => {
  const { response, deps } = await deliver(notification("DID_RENEW"), {
    tx: { ...TRANSACTION, appAccountToken: undefined },
    renewal: RENEWAL_INFO,
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 0);
  assertEquals(deps.logged.length, 1);
});

Deno.test("an Account deleted since is acknowledged, not retried", async () => {
  const { response, deps } = await deliver(
    notification("DID_RENEW"),
    { tx: TRANSACTION, renewal: RENEWAL_INFO },
    {
      recordSubscription: async () => {
        throw new NoSuchAccountError("violates foreign key constraint");
      },
    },
  );
  assertEquals(response.status, 200);
  assertEquals(deps.logged.length, 1);
});

Deno.test("TEST, a notification for another app, and one with no transaction are acknowledged and ignored", async () => {
  for (
    const outer of [
      notification("TEST", { signedTransactionInfo: undefined, signedRenewalInfo: undefined }),
      notification("DID_RENEW", { bundleId: "com.example.other" }),
      notification("SOME_FUTURE_TYPE", { signedTransactionInfo: undefined, signedRenewalInfo: undefined }),
    ]
  ) {
    const { response, deps } = await deliver(outer, { tx: TRANSACTION, renewal: RENEWAL_INFO });
    assertEquals(response.status, 200);
    assertEquals(deps.recorded.length, 0);
  }
});

Deno.test("an unknown type carrying transaction info is recorded like any other", async () => {
  const { response, deps } = await deliver(notification("SOME_FUTURE_TYPE"), {
    tx: TRANSACTION,
    renewal: RENEWAL_INFO,
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 1);
});

Deno.test("a product outside the subscription group is acknowledged and ignored", async () => {
  const { response, deps } = await deliver(notification("ONE_TIME_CHARGE"), {
    tx: { ...TRANSACTION, productId: "io.curatr.Curatr.somethingElse", expiresDate: undefined },
    renewal: RENEWAL_INFO,
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 0);
});

Deno.test("an outer payload Apple didn't sign is rejected and records nothing", async () => {
  const deps = fakeDeps({ tx: TRANSACTION, renewal: RENEWAL_INFO });
  const response = await handleAppStoreNotificationRequest(post({ signedPayload: "forged" }), deps);
  assertEquals(response.status, 400);
  assertEquals((await response.json()).error, "invalid_signature");
  assertEquals(deps.recorded.length, 0);
});

Deno.test("nested transaction or renewal info Apple didn't sign is rejected and records nothing", async () => {
  for (const signed of [{ renewal: RENEWAL_INFO }, { tx: TRANSACTION }] as Record<string, Record<string, unknown>>[]) {
    const { response, deps } = await deliver(notification("REFUND"), signed);
    assertEquals(response.status, 400);
    assertEquals((await response.json()).error, "invalid_signature");
    assertEquals(deps.recorded.length, 0);
  }
});

Deno.test("renewal info for another subscription is acknowledged, logged and records nothing", async () => {
  const { response, deps } = await deliver(notification("DID_RENEW"), {
    tx: TRANSACTION,
    renewal: { ...RENEWAL_INFO, originalTransactionId: "2000000000000999" },
  });
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 0);
  assertEquals(deps.logged.length, 1);
});

Deno.test("a body without a signedPayload, or nested JWS that aren't strings, is invalid", async () => {
  const deps = fakeDeps({ notification: notification("DID_RENEW", { signedTransactionInfo: 7 }) });
  for (const body of [{}, { signedPayload: 7 }, { signedPayload: "notification" }]) {
    const response = await handleAppStoreNotificationRequest(post(body), deps);
    assertEquals(response.status, 400);
  }
  assertEquals(deps.recorded.length, 0);
});

Deno.test("our own failure to write is a 500, so Apple retries", async () => {
  const { response } = await deliver(
    notification("DID_RENEW"),
    { tx: TRANSACTION, renewal: RENEWAL_INFO },
    {
      recordSubscription: async () => {
        throw new Error("connection refused");
      },
    },
  );
  assertEquals(response.status, 500);
});

Deno.test("anything but POST is refused", async () => {
  const response = await handleAppStoreNotificationRequest(
    new Request("https://example.com/app-store-notifications"),
    fakeDeps({}),
  );
  assertEquals(response.status, 405);
});
