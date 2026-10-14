// The real `ShareLinkDeps.openShareLink`, `loadProfile`, `submitReport`, `submitProfileReport`,
// `addReportEmail` and `signPhotoUrls`: PostgREST calls to `open_share_link`, `load_profile`,
// `submit_share_link_report`, `submit_profile_report` and `add_report_email`, as the anonymous
// role, and one call to the `sign-photo-urls` Edge Function. Each decides for themselves what an
// anonymous visitor may have -- the function checks the token, the Edge Function signs only Public
// Lists' live Photos -- so the Worker needs no key beyond the public, publishable one the app
// already ships. It borrows nobody's access.
// Plain `fetch` rather than supabase-js, to keep the Worker free of npm dependencies.
import type { ShareLinkDeps } from "./handler.ts";
import type { Profile, SharedList } from "./types.ts";

export interface SupabaseConfig {
  supabaseUrl: string;
  /** The project's publishable key (`sb_publishable_…`; a legacy anon key works the same): public,
   * never the secret or service-role one. */
  publishableKey: string;
}

/** One POST of `body` to the project, as the anonymous role. */
function postJson(
  config: SupabaseConfig,
  path: string,
  body: unknown,
): Promise<Response> {
  return fetch(`${config.supabaseUrl}/${path}`, {
    method: "POST",
    headers: {
      apikey: config.publishableKey,
      "content-type": "application/json",
    },
    body: JSON.stringify(body),
  });
}

export function makeOpenShareLink(
  config: SupabaseConfig,
): ShareLinkDeps["openShareLink"] {
  return async (token) => {
    const response = await postJson(config, "rest/v1/rpc/open_share_link", {
      p_token: token,
    });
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

export function makeLoadProfile(
  config: SupabaseConfig,
): ShareLinkDeps["loadProfile"] {
  return async (handle) => {
    const response = await postJson(config, "rest/v1/rpc/load_profile", {
      p_handle: handle,
    });
    if (response.ok) return (await response.json()) as Profile;

    const body = await response.json().catch(() => null);
    // 'CT010': no Account holds this Handle -- the dead Share Link's answer.
    if (body?.code === "CT010") return null;
    throw new Error(
      `failed to call load_profile: ${response.status} ${
        body?.message ?? response.statusText
      }`,
    );
  };
}

export function makeSubmitReport(
  config: SupabaseConfig,
): ShareLinkDeps["submitReport"] {
  return async (report) => {
    const response = await postJson(
      config,
      "rest/v1/rpc/submit_share_link_report",
      {
        p_token: report.token,
        p_entry_id: report.entryId,
        p_category: report.category,
        p_details: report.details,
      },
    );
    if (response.ok) return (await response.json()) as string;

    const body = await response.json().catch(() => null);
    // 'CT010': the token, or the Entry under it, reaches nothing -- the dead Share Link's answer.
    if (body?.code === "CT010") return null;
    throw new Error(
      `failed to call submit_share_link_report: ${response.status} ${
        body?.message ?? response.statusText
      }`,
    );
  };
}

export function makeSubmitProfileReport(
  config: SupabaseConfig,
): ShareLinkDeps["submitProfileReport"] {
  return async (report) => {
    const response = await postJson(
      config,
      "rest/v1/rpc/submit_profile_report",
      {
        p_handle: report.handle,
        p_category: report.category,
        p_details: report.details,
      },
    );
    if (response.ok) return (await response.json()) as string;

    const body = await response.json().catch(() => null);
    // 'CT010': no Account holds this Handle -- the dead Share Link's answer.
    if (body?.code === "CT010") return null;
    throw new Error(
      `failed to call submit_profile_report: ${response.status} ${
        body?.message ?? response.statusText
      }`,
    );
  };
}

export function makeAddReportEmail(
  config: SupabaseConfig,
): ShareLinkDeps["addReportEmail"] {
  return async (reportId, email) => {
    const response = await postJson(config, "rest/v1/rpc/add_report_email", {
      p_report_id: reportId,
      p_email: email,
    });
    if (response.ok) return "added";

    const body = await response.json().catch(() => null);
    if (body?.code === "CT014") return "invalid";
    if (body?.code === "CT010") return "not_found";
    throw new Error(
      `failed to call add_report_email: ${response.status} ${
        body?.message ?? response.statusText
      }`,
    );
  };
}

export function makeSignPhotoUrls(
  config: SupabaseConfig,
): ShareLinkDeps["signPhotoUrls"] {
  return async (photoIds, token) => {
    const response = await postJson(
      config,
      "functions/v1/sign-photo-urls",
      token === null ? { photo_ids: photoIds } : { token, photo_ids: photoIds },
    );
    if (!response.ok) {
      const body = await response.json().catch(() => null);
      throw new Error(
        `failed to call sign-photo-urls: ${response.status} ${
          body?.message ?? body?.error ?? response.statusText
        }`,
      );
    }
    const { urls } = (await response.json()) as {
      urls: Record<string, string>;
    };
    // The Edge Function signs against the project URL it sees, which locally is the stack's
    // internal one (http://kong:8000) that no browser can reach. Each URL's path and token are the
    // signature; the Worker serves them from the project URL it was given -- the same one
    // deployed, the reachable one locally.
    return Object.fromEntries(
      Object.entries(urls).map(([id, url]) => {
        const signed = new URL(url);
        return [
          id,
          new URL(signed.pathname + signed.search, config.supabaseUrl).href,
        ];
      }),
    );
  };
}
