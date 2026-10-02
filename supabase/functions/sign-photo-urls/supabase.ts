// Real `SignPhotoUrlsDeps` backed by supabase-js, both as service_role: `public_photo_ids` is
// executable by nobody else, and Storage would refuse an anonymous caller a signed URL for a
// private bucket. The handler is what decides who gets URLs; these only carry its decision out.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.117.2";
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

export function makeCreateSignedUrls(
  admin: SupabaseClient,
): SignPhotoUrlsDeps["createSignedUrls"] {
  return async (photoIds, expiresIn) => {
    const { data, error } = await admin.storage.from("photo").createSignedUrls(
      photoIds,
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
