// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (RecordSubscriptionDeps) with nothing to await; each test overrides only what it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import { handleRecordSubscriptionRequest, type RecordSubscriptionDeps } from "./handler.ts";
import { SignedPayloadError } from "../_shared/app-store/jws.ts";
import type { SubscriptionRecord } from "../_shared/app-store/subscription.ts";

const ACCOUNT = "5b1f2c3d-0000-4000-8000-0000000000aa";
const EXPIRES = Date.UTC(2026, 10, 12);
const SIGNED = Date.UTC(2026, 9, 12);

const TRANSACTION = {
  bundleId: "io.curatr.Curatr",
  productId: "io.curatr.Curatr.subscription.monthly",
  originalTransactionId: "2000000000000001",
  appAccountToken: ACCOUNT,
  environment: "Sandbox",
  expiresDate: EXPIRES,
  signedDate: SIGNED,
};

const RENEWAL_INFO = {
  originalTransactionId: "2000000000000001",
  gracePeriodExpiresDate: EXPIRES + 16 * 86_400_000,
  signedDate: SIGNED + 1000,
};

/** The verifier is faked as a lookup: each "JWS" here is a key into the payloads Apple signed,
 * and anything else fails verification. */
function fakeDeps(
  signed: Record<string, Record<string, unknown>>,
  overrides: Partial<RecordSubscriptionDeps> = {},
): RecordSubscriptionDeps & { recorded: SubscriptionRecord[] } {
  const recorded: SubscriptionRecord[] = [];
  return {
    getAccountId: async () => ACCOUNT,
    verifySignedPayload: async (jws) => {
      const payload = signed[jws];
      if (!payload) throw new SignedPayloadError("not signed by Apple");
      return payload;
    },
    recordSubscription: async (record) => {
      recorded.push(record);
    },
    recorded,
    ...overrides,
  };
}

function post(body: unknown): Request {
  return new Request("https://example.com/record-subscription", {
    method: "POST",
    headers: { Authorization: "Bearer token", "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("records the subscription a verified transaction carries for the calling Account", async () => {
  const deps = fakeDeps({ tx: TRANSACTION });
  const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
  assertEquals(response.status, 200);
  assertEquals(deps.recorded, [{
    accountId: ACCOUNT,
    originalTransactionId: "2000000000000001",
    productId: "io.curatr.Curatr.subscription.monthly",
    environment: "Sandbox",
    expiresAt: new Date(EXPIRES),
    gracePeriodExpiresAt: null,
    revokedAt: null,
    signedAt: new Date(SIGNED),
  }]);
});

Deno.test("an appAccountToken matches its Account whatever the UUID's letter case", async () => {
  const deps = fakeDeps({ tx: { ...TRANSACTION, appAccountToken: ACCOUNT.toUpperCase() } });
  const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
  assertEquals(response.status, 200);
  assertEquals(deps.recorded.length, 1);
});

Deno.test("verified renewal info carries Apple's billing grace period, and its signature time if newer", async () => {
  const deps = fakeDeps({ tx: TRANSACTION, renewal: RENEWAL_INFO });
  await handleRecordSubscriptionRequest(
    post({ signed_transaction: "tx", signed_renewal_info: "renewal" }),
    deps,
  );
  assertEquals(deps.recorded[0].gracePeriodExpiresAt, new Date(RENEWAL_INFO.gracePeriodExpiresDate));
  assertEquals(deps.recorded[0].signedAt, new Date(RENEWAL_INFO.signedDate));
});

Deno.test("a refunded or revoked transaction is recorded as revoked", async () => {
  const revokedAt = SIGNED + 5000;
  const deps = fakeDeps({ tx: { ...TRANSACTION, revocationDate: revokedAt } });
  await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
  assertEquals(deps.recorded[0].revokedAt, new Date(revokedAt));
});

Deno.test("a transaction Apple didn't sign records nothing", async () => {
  const deps = fakeDeps({});
  const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "forged" }), deps);
  assertEquals(response.status, 400);
  assertEquals((await response.json()).error, "invalid_signature");
  assertEquals(deps.recorded.length, 0);
});

Deno.test("a transaction bought for another Account, or for none, records nothing", async () => {
  for (const appAccountToken of ["5b1f2c3d-0000-4000-8000-0000000000bb", undefined]) {
    const deps = fakeDeps({ tx: { ...TRANSACTION, appAccountToken } });
    const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
    assertEquals(response.status, 403);
    assertEquals((await response.json()).error, "account_mismatch");
    assertEquals(deps.recorded.length, 0);
  }
});

Deno.test("a transaction for another app, or for a product that isn't the subscription, records nothing", async () => {
  for (const tx of [
    { ...TRANSACTION, bundleId: "com.example.other" },
    { ...TRANSACTION, productId: "io.curatr.Curatr.somethingElse" },
    { ...TRANSACTION, expiresDate: undefined },
  ]) {
    const deps = fakeDeps({ tx });
    const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
    assertEquals(response.status, 400);
    assertEquals((await response.json()).error, "not_a_subscription");
    assertEquals(deps.recorded.length, 0);
  }
});

Deno.test("renewal info Apple didn't sign, or for another subscription, records nothing", async () => {
  for (const [renewalKey, signed] of [
    ["forged", {}],
    ["renewal", { renewal: { ...RENEWAL_INFO, originalTransactionId: "2000000000000999" } }],
  ] as const) {
    const deps = fakeDeps({ tx: TRANSACTION, ...signed });
    const response = await handleRecordSubscriptionRequest(
      post({ signed_transaction: "tx", signed_renewal_info: renewalKey }),
      deps,
    );
    assertEquals(response.status, 400);
    assertEquals(deps.recorded.length, 0);
  }
});

Deno.test("a request without an Account is unauthorized", async () => {
  const deps = fakeDeps({ tx: TRANSACTION }, { getAccountId: async () => null });
  const response = await handleRecordSubscriptionRequest(post({ signed_transaction: "tx" }), deps);
  assertEquals(response.status, 401);
  assertEquals(deps.recorded.length, 0);
});

Deno.test("a body without a signed transaction is invalid", async () => {
  const deps = fakeDeps({ tx: TRANSACTION });
  for (const body of [{}, { signed_transaction: 7 }, { signed_transaction: "tx", signed_renewal_info: 7 }]) {
    const response = await handleRecordSubscriptionRequest(post(body), deps);
    assertEquals(response.status, 400);
    assertEquals((await response.json()).error, "invalid_request");
  }
  assertEquals(deps.recorded.length, 0);
});

Deno.test("anything but POST is refused", async () => {
  const deps = fakeDeps({ tx: TRANSACTION });
  const response = await handleRecordSubscriptionRequest(
    new Request("https://example.com/record-subscription"),
    deps,
  );
  assertEquals(response.status, 405);
});
