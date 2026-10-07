// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (UploadMigratedListIconsDeps) with nothing to await; each test overrides only what it needs.
import { assertEquals } from "jsr:@std/assert@1";
import {
  type PendingListIcon,
  uploadMigratedListIcons,
  type UploadMigratedListIconsDeps,
} from "./upload.ts";

const FIRST = "0f8fad5b-d9cb-469f-a165-70867728950e";
const SECOND = "7c9e6679-7425-40de-944b-e07fc1f90ae7";

function fakeDeps(
  pending: PendingListIcon[],
  overrides: Partial<UploadMigratedListIconsDeps> = {},
) {
  const uploads: { photoId: string; bytes: Uint8Array }[] = [];
  const cleared: string[] = [];
  const removed: string[] = [];
  const deps: UploadMigratedListIconsDeps = {
    pending: async () => pending,
    upload: async (photoId, bytes) => {
      uploads.push({ photoId, bytes });
    },
    clearPending: async (photoId) => {
      cleared.push(photoId);
      return true;
    },
    remove: async (photoId) => {
      removed.push(photoId);
    },
    ...overrides,
  };
  return { deps, uploads, cleared, removed };
}

Deno.test("uploads each pending icon's decoded bytes under its photo id, then clears it", async () => {
  const { deps, uploads, cleared } = fakeDeps([
    { photoId: FIRST, jpegBase64: btoa("\xff\xd8first") },
    { photoId: SECOND, jpegBase64: btoa("\xff\xd8second") },
  ]);

  const result = await uploadMigratedListIcons(deps);

  assertEquals(uploads.map((u) => u.photoId), [FIRST, SECOND]);
  assertEquals(
    Array.from(uploads[0].bytes),
    Array.from("\xff\xd8first", (c) => c.charCodeAt(0)),
  );
  assertEquals(cleared, [FIRST, SECOND]);
  assertEquals(result, { uploaded: [FIRST, SECOND], dropped: [], failed: [] });
});

Deno.test("a failed upload keeps the icon pending for a rerun and carries on with the rest", async () => {
  const { deps, cleared } = fakeDeps(
    [
      { photoId: FIRST, jpegBase64: btoa("first") },
      { photoId: SECOND, jpegBase64: btoa("second") },
    ],
    {
      upload: async (photoId) => {
        if (photoId === FIRST) throw new Error("storage down");
      },
    },
  );

  const result = await uploadMigratedListIcons(deps);

  assertEquals(cleared, [SECOND]);
  assertEquals(result.uploaded, [SECOND]);
  assertEquals(result.failed, [{ photoId: FIRST, error: "storage down" }]);
});

Deno.test("bytes that aren't base64 fail that icon alone, without uploading anything for it", async () => {
  const { deps, uploads } = fakeDeps([
    { photoId: FIRST, jpegBase64: "not base64!" },
  ]);

  const result = await uploadMigratedListIcons(deps);

  assertEquals(uploads, []);
  assertEquals(result.failed.map((f) => f.photoId), [FIRST]);
});

Deno.test("an icon replaced while it uploaded has its just-uploaded bytes deleted again", async () => {
  // The owner changed icon between the read and the clear: the purge trigger already dropped the
  // pending row, and queued its delete possibly before these bytes landed.
  const { deps, removed } = fakeDeps(
    [{ photoId: FIRST, jpegBase64: btoa("first") }],
    { clearPending: async () => false },
  );

  const result = await uploadMigratedListIcons(deps);

  assertEquals(removed, [FIRST]);
  assertEquals(result, { uploaded: [], dropped: [FIRST], failed: [] });
});

Deno.test("nothing pending does nothing", async () => {
  const { deps, uploads } = fakeDeps([]);

  const result = await uploadMigratedListIcons(deps);

  assertEquals(uploads, []);
  assertEquals(result, { uploaded: [], dropped: [], failed: [] });
});
