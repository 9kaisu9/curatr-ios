// #114 end to end against a real local Supabase project (`supabase start`, then `supabase db
// reset`): App Store Server Notifications run through the real handler, lookup and
// `record_app_store_subscription`, with only Apple's signature faked. The handler tests cover each
// notification type; this shows the database agreeing -- a late delivery changes nothing, a
// notification without an appAccountToken reaches the Account already holding the subscription,
// and a refund leaves that Account no longer subscribed.
//
//   deno test --allow-net --allow-env supabase/tests/integration/
import { assertEquals } from "jsr:@std/assert@1";
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import postgres from "npm:postgres@3.4.7";
import { handleAppStoreNotificationRequest } from "../../functions/app-store-notifications/handler.ts";
import {
  makeFindAccountId,
  makeRecordSubscription,
} from "../../functions/app-store-notifications/supabase.ts";
import { SignedPayloadError } from "../../functions/_shared/app-store/jws.ts";

const sql = postgres(
  Deno.env.get("SUPABASE_DB_URL") ??
    "postgresql://postgres:postgres@127.0.0.1:54322/postgres",
  { onnotice: () => {} },
);
const admin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321",
  // What `supabase start` prints for every local project; not a secret.
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU",
);

const DAY = 86_400_000;

/** Delivers one notification whose transaction Apple "signed" as given. */
async function deliver(
  notificationType: string,
  transaction: Record<string, unknown>,
): Promise<number> {
  const signed: Record<string, Record<string, unknown>> = {
    notification: {
      notificationType,
      signedDate: transaction.signedDate,
      data: { bundleId: "io.curatr.Curatr", environment: "Sandbox", signedTransactionInfo: "tx" },
    },
    tx: transaction,
  };
  const response = await handleAppStoreNotificationRequest(
    new Request("http://localhost/app-store-notifications", {
      method: "POST",
      body: JSON.stringify({ signedPayload: "notification" }),
    }),
    {
      // deno-lint-ignore require-await -- the real verifier is async; this fake has nothing to await
      verifySignedPayload: async (jws) => {
        if (!signed[jws]) throw new SignedPayloadError("not signed");
        return signed[jws];
      },
      findAccountId: makeFindAccountId(admin),
      recordSubscription: makeRecordSubscription(admin),
      log: () => {},
    },
  );
  await response.body?.cancel();
  return response.status;
}

async function row(accountId: string) {
  const [found] = await sql`
    select expires_at, revoked_at, account_is_subscribed(account_id) as subscribed
    from app_store_subscription where account_id = ${accountId}`;
  return found;
}

Deno.test({
  name: "notifications keep an Account's subscription row current, newest signature first",
  sanitizeResources: false,
  sanitizeOps: false,
  async fn() {
    const accountId = crypto.randomUUID();
    const originalTransactionId = `114${Date.now()}`;
    const now = Date.now();
    await sql`insert into auth.users (instance_id, id, aud, role, email)
      values ('00000000-0000-0000-0000-000000000000', ${accountId}, 'authenticated',
              'authenticated', ${`${accountId}@test.local`})`;
    try {
      const transaction = {
        bundleId: "io.curatr.Curatr",
        productId: "io.curatr.Curatr.subscription.monthly",
        originalTransactionId,
        appAccountToken: accountId,
        environment: "Sandbox",
        expiresDate: now + 30 * DAY,
        signedDate: now,
      };

      assertEquals(await deliver("DID_RENEW", transaction), 200);
      assertEquals((await row(accountId)).subscribed, true);

      // An earlier signature, delivered late, leaves the row as it is.
      assertEquals(
        await deliver("DID_RENEW", { ...transaction, expiresDate: now + DAY, signedDate: now - DAY }),
        200,
      );
      assertEquals((await row(accountId)).expires_at, new Date(now + 30 * DAY));

      // A refund for an offer code redeemed outside the app carries no appAccountToken, and finds
      // its Account by the subscription it already holds.
      assertEquals(
        await deliver("REFUND", {
          ...transaction,
          appAccountToken: undefined,
          revocationDate: now + 1000,
          signedDate: now + 1000,
        }),
        200,
      );
      const refunded = await row(accountId);
      assertEquals(refunded.revoked_at, new Date(now + 1000));
      assertEquals(refunded.subscribed, false);

      // A subscription no Account holds is acknowledged and recorded nowhere.
      const stray = `${originalTransactionId}9`;
      assertEquals(
        await deliver("DID_RENEW", { ...transaction, originalTransactionId: stray, appAccountToken: undefined }),
        200,
      );
      const [{ count }] =
        await sql`select count(*)::int from app_store_subscription where original_transaction_id = ${stray}`;
      assertEquals(count, 0);

      // Nor is one for an Account deleted since.
      assertEquals(
        await deliver("DID_RENEW", { ...transaction, appAccountToken: crypto.randomUUID(), signedDate: now + 2000 }),
        200,
      );
    } finally {
      await sql`delete from auth.users where id = ${accountId}`;
      await sql.end();
    }
  },
});
