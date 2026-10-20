// Where an anonymous web Report enters (#113): the Share Link page's Reports on a List or an Entry
// (#93) and a Profile page's (#94). Only the Worker (worker/) may call it, proving so with a secret
// it shares with this function and no one else -- because only the Worker can vouch for the
// visitor's IP, which it reads from Cloudflare's `CF-Connecting-IP` and passes on. The Report is
// then recorded with that IP, as service_role, by `submit_web_share_link_report` or
// `submit_web_profile_report`, which also hold each IP and each subject to their limits.
// ADR-0011 is why this, not the anonymous RPCs the Worker used to call.
//
// Independent of Deno.serve and supabase-js: the recording is a `deps` function, so the request
// lifecycle is testable with fakes and no network, mirroring sign-photo-urls. `index.ts` wires the
// real implementations in.

/** `report_category`. Copyright isn't one (CONTEXT.md, Report). */
const REPORT_CATEGORIES = [
  "sexual_content",
  "violence_or_hate",
  "harassment",
  "illegal",
  "other",
] as const;

type ReportCategory = typeof REPORT_CATEGORIES[number];

/** A Share Link token's shape (`new_share_link_token`). */
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{32}$/;

/** A Handle's shape, in any case -- the RPC folds it. */
const HANDLE_PATTERN = /^[A-Za-z0-9_]{3,20}$/;

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Loosely an IPv4 or IPv6 address: only what one can hold. Postgres's `inet` is the real check;
 * this keeps anything else from reaching it as a server error. */
const IP_PATTERN = /^[0-9A-Fa-f:.]{2,45}$/;

export interface ShareLinkWebReport {
  token: string;
  /** Null for a Report on the List as a whole. */
  entryId: string | null;
  category: ReportCategory;
  details: string;
  reporterIp: string;
}

export interface ProfileWebReport {
  handle: string;
  category: ReportCategory;
  details: string;
  reporterIp: string;
}

/** What recording a web Report came to: its id; nothing, because a limit dropped it; or nothing,
 * because the Share Link, Entry or Handle reaches nothing ('CT010'). */
export type RecordOutcome =
  | { kind: "recorded"; reportId: string }
  | { kind: "dropped" }
  | { kind: "dead_link" };

export interface SubmitWebReportDeps {
  /** The secret the Worker sends as `x-worker-secret`. Empty refuses every request. */
  workerSecret: string;
  /** `submit_web_share_link_report`. Throws only when recording itself failed. */
  recordShareLinkReport(report: ShareLinkWebReport): Promise<RecordOutcome>;
  /** `submit_web_profile_report`. Throws only when recording itself failed. */
  recordProfileReport(report: ProfileWebReport): Promise<RecordOutcome>;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/** Whether `presented` is `expected`, taking as long whatever their first difference. */
function secretMatches(presented: string | null, expected: string): boolean {
  if (presented === null || expected === "") return false;
  const a = new TextEncoder().encode(presented);
  const b = new TextEncoder().encode(expected);
  let difference = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) difference |= (a[i] ?? 0) ^ b[i];
  return difference === 0;
}

type WebReport =
  | { kind: "share_link"; report: ShareLinkWebReport }
  | { kind: "profile"; report: ProfileWebReport };

function parseWebReport(body: unknown): WebReport | string {
  if (typeof body !== "object" || body === null) {
    return "body must be an object";
  }
  const { kind, token, entry_id, handle, category, details, reporter_ip } =
    body as Record<string, unknown>;
  if (
    typeof category !== "string" ||
    !(REPORT_CATEGORIES as readonly string[]).includes(category)
  ) {
    return "category must be a report_category";
  }
  if (typeof details !== "string") return "details must be a string";
  if (typeof reporter_ip !== "string" || !IP_PATTERN.test(reporter_ip)) {
    return "reporter_ip must be an IP address";
  }
  const shared = {
    category: category as ReportCategory,
    details,
    reporterIp: reporter_ip,
  };

  if (kind === "share_link") {
    if (typeof token !== "string" || !TOKEN_PATTERN.test(token)) {
      return "token must be a Share Link token";
    }
    if (
      entry_id !== null &&
      (typeof entry_id !== "string" || !UUID_PATTERN.test(entry_id))
    ) {
      return "entry_id must be a uuid or null";
    }
    return {
      kind,
      report: { token, entryId: entry_id, ...shared },
    };
  }
  if (kind === "profile") {
    if (typeof handle !== "string" || !HANDLE_PATTERN.test(handle)) {
      return "handle must be a Handle";
    }
    return { kind, report: { handle, ...shared } };
  }
  return 'kind must be "share_link" or "profile"';
}

/**
 * Handles one `POST /submit-web-report` from the Worker, carrying `x-worker-secret`, with
 * `{"kind": "share_link", "token", "entry_id", "category", "details", "reporter_ip"}` or
 * `{"kind": "profile", "handle", "category", "details", "reporter_ip"}`. Answers
 * `{"outcome": "recorded", "report_id"}`, `{"outcome": "dropped"}` or `{"outcome": "dead_link"}`.
 */
export async function handleSubmitWebReportRequest(
  req: Request,
  deps: SubmitWebReportDeps,
): Promise<Response> {
  if (!secretMatches(req.headers.get("x-worker-secret"), deps.workerSecret)) {
    return jsonResponse(401, { error: "unauthorized" });
  }
  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return jsonResponse(400, {
      error: "invalid_request",
      message: "body must be valid JSON",
    });
  }
  const request = parseWebReport(body);
  if (typeof request === "string") {
    return jsonResponse(400, { error: "invalid_request", message: request });
  }

  let outcome: RecordOutcome;
  try {
    outcome = request.kind === "share_link"
      ? await deps.recordShareLinkReport(request.report)
      : await deps.recordProfileReport(request.report);
  } catch (error) {
    console.error("failed to record a web Report", error);
    return jsonResponse(500, { error: "recording_failed" });
  }
  return jsonResponse(
    200,
    outcome.kind === "recorded"
      ? { outcome: "recorded", report_id: outcome.reportId }
      : { outcome: outcome.kind },
  );
}
