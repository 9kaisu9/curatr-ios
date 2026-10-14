// Entry point: wires the real Supabase client into `handleSignPhotoUrlsRequest` and serves it.
// Deliberately the thinnest possible glue, mirroring transcribe-audio/index.ts. Deployed with JWT
// verification off (supabase/config.toml), since its callers have no Account.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { handleSignPhotoUrlsRequest } from "./handler.ts";
import {
  makeCreateSignedUrls,
  makePublicPhotoIds,
  makeShareLinkPhotoIds,
} from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const admin = createClient(supabaseUrl, serviceRoleKey);

Deno.serve((req) =>
  handleSignPhotoUrlsRequest(req, {
    publicPhotoIds: makePublicPhotoIds(admin),
    shareLinkPhotoIds: makeShareLinkPhotoIds(admin),
    createSignedUrls: makeCreateSignedUrls(admin),
  })
);
