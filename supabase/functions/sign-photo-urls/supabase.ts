// Real `SignPhotoUrlsDeps` backed by supabase-js, nearly all as service_role: the Share Link and
// public lookups are executable by nobody else, and Storage would refuse an anonymous caller a
// signed URL for a private bucket. The grant-link lookup is the exception: it runs as the caller,
// since whether a claimed link still opens depends on who's asking. The handler is what decides
// who gets URLs; these only carry its decision out.
import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.117.2";
import type { SignPhotoUrlsDeps } from "./handler.ts";

export function makePublicPhotoIds(
  admin: SupabaseClient,
): SignPhotoUrlsDeps["publicPhotoIds"] {
  return async (photoIds) => {
    const { data, error } = await admin.rpc("public_photo_ids", {
      p_photo_ids: photoIds,
    });
    if (error) {
      throw new Error(`failed to call public_photo_ids: ${error.message}`);
    }
    return (data ?? []) as string[];
  };
}

export function makeShareLinkPhotoIds(
  admin: SupabaseClient,
): SignPhotoUrlsDeps["shareLinkPhotoIds"] {
  return async (token, photoIds) => {
    const { data, error } = await admin.rpc("share_link_photo_ids", {
      p_token: token,
      p_photo_ids: photoIds,
    });
    if (error) {
      throw new Error(`failed to call share_link_photo_ids: ${error.message}`);
    }
    return (data ?? []) as string[];
  };
}

/** Asks as the caller, forwarding their Authorization; with none, as no Account at all, under the
 * anon key alone -- as the app's signed-out preview does. */
export function makeGrantLinkPhotoIds(
  supabaseUrl: string,
  anonKey: string,
): SignPhotoUrlsDeps["grantLinkPhotoIds"] {
  return async (token, photoIds, authorization) => {
    const client = createClient(supabaseUrl, anonKey, {
      global: authorization
        ? { headers: { Authorization: authorization } }
        : {},
      auth: { persistSession: false },
    });
    const { data, error } = await client.rpc("grant_link_photo_ids", {
      p_token: token,
      p_photo_ids: photoIds,
    });
    if (error) {
      throw new Error(`failed to call grant_link_photo_ids: ${error.message}`);
    }
    return (data ?? []) as string[];
  };
}

export function makeCreateSignedUrls(
  admin: SupabaseClient,
): SignPhotoUrlsDeps["createSignedUrls"] {
  return async (objectNames, expiresIn) => {
    const { data, error } = await admin.storage.from("photo").createSignedUrls(
      objectNames,
      expiresIn,
    );
    if (error) {
      throw new Error(`failed to sign Photo URLs: ${error.message}`);
    }
    const urls: Record<string, string> = {};
    for (const item of data ?? []) {
      if (item.path && item.signedUrl && !item.error) {
        urls[item.path] = item.signedUrl;
      }
    }
    return urls;
  };
}
