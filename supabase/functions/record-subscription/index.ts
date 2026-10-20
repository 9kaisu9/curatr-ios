// Entry point: wires the real Supabase client and Apple's pinned root into
// `handleRecordSubscriptionRequest` and serves it. Everything with actual logic lives in handler.ts
// and _shared/app-store, covered by their own tests -- this file is deliberately the thinnest
// possible glue, mirroring extract-entry/index.ts.
//
// APP_STORE_ALLOW_XCODE=true accepts transactions from Xcode's StoreKit testing, which no Apple
// root can vouch for. Set it only in the env file local `supabase functions serve` reads, never as
// a deployed project's secret -- see jws.ts's `allowXcode`.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { APPLE_ROOT_CA_G3 } from "../_shared/app-store/apple-root-ca-g3.ts";
import { verifySignedPayload } from "../_shared/app-store/jws.ts";
import { handleRecordSubscriptionRequest } from "./handler.ts";
import { makeGetAccountId, makeRecordSubscription } from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const allowXcode = Deno.env.get("APP_STORE_ALLOW_XCODE") === "true";

// service_role: the only client allowed to call record_app_store_subscription.
const admin = createClient(supabaseUrl, serviceRoleKey);

Deno.serve((req) =>
  handleRecordSubscriptionRequest(req, {
    getAccountId: makeGetAccountId(supabaseUrl, anonKey),
    verifySignedPayload: (jws) =>
      verifySignedPayload(jws, { trustedRoot: APPLE_ROOT_CA_G3, allowXcode }),
    recordSubscription: makeRecordSubscription(admin),
  })
);
