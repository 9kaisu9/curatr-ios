// Finishes 20261007120000_list_icon_photo.sql's move of inline List icons into Storage (#105). The
// migration can't upload bytes from SQL, so it parked each icon's base64 JPEG in
// `list_icon_pending_upload` under the photo id the List now names. This uploads each one to the
// `photo` bucket and clears its row. Safe to rerun: an icon that fails stays pending for next time,
// and a retried upload overwrites whatever an interrupted one left.
//
// Independent of supabase-js, like the Edge Functions' handlers: the four steps are `deps`, so the
// ordering and the failure handling are testable with fakes. `main.ts` wires the real ones in.

export interface PendingListIcon {
  photoId: string;
  jpegBase64: string;
}

export interface UploadMigratedListIconsDeps {
  /** Every row of `list_icon_pending_upload`. */
  pending(): Promise<PendingListIcon[]>;
  /** Stores `bytes` as the `photo` bucket's object `photoId`, replacing any earlier attempt. */
  upload(photoId: string, bytes: Uint8Array): Promise<void>;
  /** Deletes the icon's pending row; false if it was already gone. */
  clearPending(photoId: string): Promise<boolean>;
  /** Deletes the `photo` bucket's object `photoId`. */
  remove(photoId: string): Promise<void>;
}

export interface UploadMigratedListIconsResult {
  uploaded: string[];
  /** Replaced or removed by the owner mid-upload, so uploaded and then deleted again. */
  dropped: string[];
  /** Still pending: rerun to try them again. */
  failed: { photoId: string; error: string }[];
}

function decodeBase64(base64: string): Uint8Array {
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}

export async function uploadMigratedListIcons(
  deps: UploadMigratedListIconsDeps,
): Promise<UploadMigratedListIconsResult> {
  const result: UploadMigratedListIconsResult = {
    uploaded: [],
    dropped: [],
    failed: [],
  };

  for (const { photoId, jpegBase64 } of await deps.pending()) {
    try {
      await deps.upload(photoId, decodeBase64(jpegBase64));
      // A pending row gone by now means the owner replaced or removed the icon after it was read.
      // The purge trigger dropped the row and queued a delete, which may have run before these
      // bytes landed -- so delete them again, or they'd sit in Storage with nothing claiming them.
      if (await deps.clearPending(photoId)) {
        result.uploaded.push(photoId);
      } else {
        await deps.remove(photoId);
        result.dropped.push(photoId);
      }
    } catch (error) {
      result.failed.push({
        photoId,
        error: error instanceof Error ? error.message : String(error),
      });
    }
  }

  return result;
}
