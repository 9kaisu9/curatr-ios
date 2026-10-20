// Entry point: wires the real Supabase client and Apple's pinned root into
// `handleAppStoreNotificationRequest` and serves it. Everything with actual logic lives in
// handler.ts and _shared/app-store, covered by their own tests -- this file is deliberately the
// thinnest possible glue, mirroring record-subscription/index.ts.
//
// Apple posts here for both environments: set this function's URL as both the Sandbox and the
// Production Server Notifications URL (V2) in App Store Connect. There is no APP_STORE_ALLOW_XCODE
// here: Xcode's StoreKit testing never sends server notifications.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { APPLE_ROOT_CA_G3 } from "../_shared/app-store/apple-root-ca-g3.ts";
import { verifySignedPayload } from "../_shared/app-store/jws.ts";
import { handleAppStoreNotificationRequest } from "./handler.ts";
import { makeFindAccountId, makeRecordSubscription } from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const admin = createClient(supabaseUrl, serviceRoleKey);

Deno.serve((req) =>
  handleAppStoreNotificationRequest(req, {
    verifySignedPayload: (jws) =>
      verifySignedPayload(jws, { trustedRoot: APPLE_ROOT_CA_G3, allowXcode: false }),
    findAccountId: makeFindAccountId(admin),
    recordSubscription: makeRecordSubscription(admin),
    log: (message, details) => console.warn(message, details),
  })
);
