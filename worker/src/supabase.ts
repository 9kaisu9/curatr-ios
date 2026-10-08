// The real `ShareLinkDeps.openShareLink`: one PostgREST call to `open_share_link`, as the
// anonymous role. That function is security definer and checks the token itself, so the Worker
// needs no key beyond the public, publishable one the app already ships -- it borrows nobody's
// access.
// Plain `fetch` rather than supabase-js, to keep the Worker free of npm dependencies.
import type { ShareLinkDeps } from "./handler.ts";
import type { SharedList } from "./types.ts";

export interface SupabaseConfig {
  supabaseUrl: string;
  /** The project's publishable key (`sb_publishable_…`; a legacy anon key works the same): public,
   * never the secret or service-role one. */
  publishableKey: string;
}

export function makeOpenShareLink(
  config: SupabaseConfig,
): ShareLinkDeps["openShareLink"] {
  return async (token) => {
    const response = await fetch(
      `${config.supabaseUrl}/rest/v1/rpc/open_share_link`,
      {
        method: "POST",
        headers: {
          apikey: config.publishableKey,
          "content-type": "application/json",
        },
        body: JSON.stringify({ p_token: token }),
      },
    );
    if (response.ok) return (await response.json()) as SharedList;

    const body = await response.json().catch(() => null);
    // 'CT010' is every way a token can fail to reach a List, deliberately one answer.
    if (body?.code === "CT010") return null;
    throw new Error(
      `failed to call open_share_link: ${response.status} ${
        body?.message ?? response.statusText
      }`,
    );
  };
}
