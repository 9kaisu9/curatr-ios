// The real `ShareLinkDeps.openShareLink`, `loadProfile`, `submitReport`, `submitProfileReport`,
// `submitIntimateImageReport`, `addReportEmail` and `signPhotoUrls`: PostgREST calls to `open_share_link`, `load_profile` and
// `add_report_email`, as the anonymous role, and calls to the `sign-photo-urls` and
// `submit-web-report` Edge Functions. Each decides for themselves what an anonymous visitor may
// have -- the function checks the token, the Edge Function signs only Public Lists' live Photos --
// so for reading, the Worker needs no key beyond the public, publishable one the app already
// ships. It borrows nobody's access.
//
// Reports are the one exception (ADR-0011). Each carries the visitor's IP, which only the Worker
// can vouch for, so `submit-web-report` takes them from the Worker alone: the Worker proves itself
// with a secret it shares with that function, `workerReportSecret`. That secret opens nothing but
// recording a web Report.
// Plain `fetch` rather than supabase-js, to keep the Worker free of npm dependencies.
import type { ReportOutcome, ShareLinkDeps } from "./handler.ts";
import type { Profile, SharedList } from "./types.ts";

export interface SupabaseConfig {
  supabaseUrl: string;
  /** The project's publishable key (`sb_publishable_…`; a legacy anon key works the same): public,
   * never the secret or service-role one. */
  publishableKey: string;
}

/** One POST of `body` to the project, as the anonymous role, with any `headers` besides. */
function postJson(
  config: SupabaseConfig,
  path: string,
  body: unknown,
  headers: Record<string, string> = {},
): Promise<Response> {
  return fetch(`${config.supabaseUrl}/${path}`, {
    method: "POST",
    headers: {
      apikey: config.publishableKey,
      "content-type": "application/json",
      ...headers,
    },
    body: JSON.stringify(body),
  });
}

/** One Report to `submit-web-report`, as the Worker, and what it came to. */
async function submitWebReport(
  config: SupabaseConfig,
  workerReportSecret: string,
  body: Record<string, unknown>,
): Promise<ReportOutcome> {
  const response = await postJson(
    config,
    "functions/v1/submit-web-report",
    body,
    { "x-worker-secret": workerReportSecret },
  );
  const answer = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error(
      `failed to call submit-web-report: ${response.status} ${
        answer?.message ?? answer?.error ?? response.statusText
      }`,
    );
  }
  switch (answer?.outcome) {
    case "recorded":
      return { kind: "recorded", reportId: answer.report_id as string };
    case "dropped":
      return { kind: "dropped" };
    // The token, or the Entry under it, or the Handle, reaches nothing -- the dead link's answer.
    case "dead_link":
      return { kind: "dead_link" };
    case "invalid":
      return { kind: "invalid", message: String(answer.message ?? "") };
    default:
      throw new Error(
        `submit-web-report answered ${JSON.stringify(answer)}`,
      );
  }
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
  workerReportSecret: string,
): ShareLinkDeps["submitReport"] {
  return (report) =>
    submitWebReport(config, workerReportSecret, {
      kind: "share_link",
      token: report.token,
      entry_id: report.entryId,
      category: report.category,
      details: report.details,
      reporter_ip: report.reporterIp,
    });
}

export function makeSubmitProfileReport(
  config: SupabaseConfig,
  workerReportSecret: string,
): ShareLinkDeps["submitProfileReport"] {
  return (report) =>
    submitWebReport(config, workerReportSecret, {
      kind: "profile",
      handle: report.handle,
      category: report.category,
      details: report.details,
      reporter_ip: report.reporterIp,
    });
}

export function makeSubmitIntimateImageReport(
  config: SupabaseConfig,
  workerReportSecret: string,
): ShareLinkDeps["submitIntimateImageReport"] {
  return (report) =>
    submitWebReport(config, workerReportSecret, {
      kind: "intimate_image",
      token: report.token,
      entry_id: report.entryId,
      subject_role: report.subjectRole,
      declared: report.declared,
      email: report.email,
      details: report.details,
      reporter_ip: report.reporterIp,
    });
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
