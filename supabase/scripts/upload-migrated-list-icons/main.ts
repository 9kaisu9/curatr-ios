// Runs `uploadMigratedListIcons` against a real project, as service_role: the pending table grants
// nobody else anything, and the upload must bypass the bucket's per-Account policies. Run once per
// environment after applying 20261007120000_list_icon_photo.sql:
//
//   SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... \
//     deno run --allow-net --allow-env supabase/scripts/upload-migrated-list-icons/main.ts
//
// Exits non-zero while any icon is still pending, so a rerun is obviously needed.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { uploadMigratedListIcons } from "./upload.ts";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const result = await uploadMigratedListIcons({
  pending: async () => {
    const { data, error } = await admin
      .from("list_icon_pending_upload")
      .select("photo_id,jpeg_base64");
    if (error) throw new Error(`failed to read pending icons: ${error.message}`);
    return (data ?? []).map((row) => ({
      photoId: row.photo_id as string,
      jpegBase64: row.jpeg_base64 as string,
    }));
  },
  upload: async (photoId, bytes) => {
    const { error } = await admin.storage.from("photo").upload(photoId, bytes, {
      contentType: "image/jpeg",
      upsert: true,
    });
    if (error) throw new Error(error.message);
  },
  clearPending: async (photoId) => {
    const { data, error } = await admin
      .from("list_icon_pending_upload")
      .delete()
      .eq("photo_id", photoId)
      .select("photo_id");
    if (error) throw new Error(error.message);
    return (data ?? []).length > 0;
  },
  remove: async (photoId) => {
    const { error } = await admin.storage.from("photo").remove([photoId]);
    if (error) throw new Error(error.message);
  },
});

console.log(JSON.stringify(result, null, 2));
if (result.failed.length > 0) Deno.exit(1);
