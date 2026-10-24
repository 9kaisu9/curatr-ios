// deno-lint-ignore-file require-await -- fakeDeps's defaults satisfy an async interface
// (SubmitWebReportDeps) with nothing to await; each test overrides only the fields it cares about.
import { assertEquals } from "jsr:@std/assert@1";
import {
  handleSubmitWebReportRequest,
  type IntimateImageWebReport,
  type ProfileWebReport,
  type ShareLinkWebReport,
  type SubmitWebReportDeps,
} from "./handler.ts";

const SECRET = "worker-report-secret-for-tests";
const TOKEN = "q8Zr3mKx_1-vYb2NcT0pLw9hUe4sJdAf";
const DEAD_TOKEN = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const ENTRY_ID = "3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c";
const REPORT_ID = "0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d";
/** An IP the fake limits have already heard from five times this hour. */
const NOISY_IP = "198.51.100.66";

function fakeDeps(
  overrides: Partial<SubmitWebReportDeps> = {},
): SubmitWebReportDeps & {
  shareLinkReports: ShareLinkWebReport[];
  profileReports: ProfileWebReport[];
  intimateImageReports: IntimateImageWebReport[];
} {
  const shareLinkReports: ShareLinkWebReport[] = [];
  const profileReports: ProfileWebReport[] = [];
  const intimateImageReports: IntimateImageWebReport[] = [];
  return {
    workerSecret: SECRET,
    // As `submit_web_share_link_report` answers.
    recordShareLinkReport: async (report) => {
      if (report.token === DEAD_TOKEN) return { kind: "dead_link" };
      if (report.reporterIp === NOISY_IP) return { kind: "dropped" };
      shareLinkReports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    // As `submit_web_profile_report` answers.
    recordProfileReport: async (report) => {
      if (report.handle === "nobody") return { kind: "dead_link" };
      if (report.reporterIp === NOISY_IP) return { kind: "dropped" };
      profileReports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    // As `submit_web_intimate_image_report` answers: never dropped, 'CT014' without its
    // declarations.
    recordIntimateImageReport: async (report) => {
      if (report.token === DEAD_TOKEN) return { kind: "dead_link" };
      if (!report.declared) {
        return { kind: "invalid", message: "an intimate image Report needs its declarations" };
      }
      intimateImageReports.push(report);
      return { kind: "recorded", reportId: REPORT_ID };
    },
    shareLinkReports,
    profileReports,
    intimateImageReports,
    ...overrides,
  };
}

function postRequest(
  body: unknown,
  secret: string | null = SECRET,
): Request {
  const headers: Record<string, string> = {
    "content-type": "application/json",
  };
  if (secret !== null) headers["x-worker-secret"] = secret;
  return new Request("https://example.com/submit-web-report", {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

const SHARE_LINK_BODY = {
  kind: "share_link",
  token: TOKEN,
  entry_id: ENTRY_ID,
  category: "harassment",
  details: "Insults a named person.",
  reporter_ip: "203.0.113.1",
};

const PROFILE_BODY = {
  kind: "profile",
  handle: "kaisu",
  category: "other",
  details: "The display name is a slur.",
  reporter_ip: "2001:db8::1",
};

Deno.test("refuses a request without the Worker's secret, or with the wrong one, recording nothing", async () => {
  for (const secret of [null, "", "guess", `${SECRET}x`, SECRET.slice(1)]) {
    const deps = fakeDeps();
    const response = await handleSubmitWebReportRequest(
      postRequest(SHARE_LINK_BODY, secret),
      deps,
    );
    assertEquals(response.status, 401, JSON.stringify(secret));
    assertEquals(deps.shareLinkReports, []);
  }
});

Deno.test("refuses everyone when no secret is configured, rather than everyone with an empty one", async () => {
  const deps = fakeDeps({ workerSecret: "" });
  for (const secret of [null, ""]) {
    const response = await handleSubmitWebReportRequest(
      postRequest(SHARE_LINK_BODY, secret),
      deps,
    );
    assertEquals(response.status, 401);
  }
  assertEquals(deps.shareLinkReports, []);
});

Deno.test("rejects a non-POST request", async () => {
  const response = await handleSubmitWebReportRequest(
    new Request("https://example.com/submit-web-report", {
      method: "GET",
      headers: { "x-worker-secret": SECRET },
    }),
    fakeDeps(),
  );
  assertEquals(response.status, 405);
});

Deno.test("records a Share Link Report with the visitor's IP, answering its id", async () => {
  const deps = fakeDeps();
  const response = await handleSubmitWebReportRequest(
    postRequest(SHARE_LINK_BODY),
    deps,
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    outcome: "recorded",
    report_id: REPORT_ID,
  });
  assertEquals(deps.shareLinkReports, [{
    token: TOKEN,
    entryId: ENTRY_ID,
    category: "harassment",
    details: "Insults a named person.",
    reporterIp: "203.0.113.1",
  }]);

  const listReport = await handleSubmitWebReportRequest(
    postRequest({ ...SHARE_LINK_BODY, entry_id: null }),
    deps,
  );
  assertEquals(listReport.status, 200);
  assertEquals(deps.shareLinkReports[1].entryId, null);
});

Deno.test("records a Profile Report with the visitor's IP", async () => {
  const deps = fakeDeps();
  const response = await handleSubmitWebReportRequest(
    postRequest(PROFILE_BODY),
    deps,
  );
  assertEquals(await response.json(), {
    outcome: "recorded",
    report_id: REPORT_ID,
  });
  assertEquals(deps.profileReports, [{
    handle: "kaisu",
    category: "other",
    details: "The display name is a slur.",
    reporterIp: "2001:db8::1",
  }]);
  assertEquals(deps.shareLinkReports, []);
});

Deno.test("a Report a limit drops answers so, with no id, for the Worker to confirm all the same", async () => {
  for (const body of [SHARE_LINK_BODY, PROFILE_BODY]) {
    const deps = fakeDeps();
    const response = await handleSubmitWebReportRequest(
      postRequest({ ...body, reporter_ip: NOISY_IP }),
      deps,
    );
    assertEquals(response.status, 200);
    assertEquals(await response.json(), { outcome: "dropped" });
  }
});

Deno.test("a dead Share Link or unknown Handle answers as the dead link", async () => {
  for (
    const body of [
      { ...SHARE_LINK_BODY, token: DEAD_TOKEN },
      { ...PROFILE_BODY, handle: "nobody" },
    ]
  ) {
    const response = await handleSubmitWebReportRequest(
      postRequest(body),
      fakeDeps(),
    );
    assertEquals(response.status, 200);
    assertEquals(await response.json(), { outcome: "dead_link" });
  }
});

Deno.test("rejects a body that isn't a Report it can record", async () => {
  for (
    const body of [
      "nope",
      {},
      { ...SHARE_LINK_BODY, kind: "entry" },
      { ...SHARE_LINK_BODY, token: "short" },
      { ...SHARE_LINK_BODY, entry_id: "not-a-uuid" },
      { ...SHARE_LINK_BODY, category: "copyright" },
      { ...SHARE_LINK_BODY, details: 42 },
      { ...SHARE_LINK_BODY, reporter_ip: undefined },
      { ...SHARE_LINK_BODY, reporter_ip: "not an ip" },
      { ...PROFILE_BODY, handle: "x" },
    ]
  ) {
    const deps = fakeDeps();
    const response = await handleSubmitWebReportRequest(
      postRequest(body),
      deps,
    );
    assertEquals(response.status, 400, JSON.stringify(body));
    assertEquals(deps.shareLinkReports, []);
    assertEquals(deps.profileReports, []);
  }
});

Deno.test("a failure to record is a server error, never a confirmation", async () => {
  const deps = fakeDeps({
    recordShareLinkReport: async () => {
      throw new Error("db down");
    },
  });
  const response = await handleSubmitWebReportRequest(
    postRequest(SHARE_LINK_BODY),
    deps,
  );
  assertEquals(response.status, 500);
  assertEquals(await response.json(), { error: "recording_failed" });
});

Deno.test("records an intimate image Report with its declarations and address, never dropped", async () => {
  const deps = fakeDeps();
  const response = await handleSubmitWebReportRequest(
    postRequest({
      kind: "intimate_image",
      token: TOKEN,
      entry_id: ENTRY_ID,
      subject_role: "subject",
      declared: true,
      email: "me@example.com",
      details: "",
      reporter_ip: NOISY_IP,
    }),
    deps,
  );

  assertEquals(response.status, 200);
  assertEquals(await response.json(), { outcome: "recorded", report_id: REPORT_ID });
  assertEquals(deps.intimateImageReports, [{
    token: TOKEN,
    entryId: ENTRY_ID,
    subjectRole: "subject",
    declared: true,
    email: "me@example.com",
    details: "",
    reporterIp: NOISY_IP,
  }]);
});

Deno.test("an intimate image Report the database can't accept answers as invalid, with why", async () => {
  const response = await handleSubmitWebReportRequest(
    postRequest({
      kind: "intimate_image",
      token: TOKEN,
      entry_id: ENTRY_ID,
      subject_role: "acting_for_subject",
      declared: false,
      email: "me@example.com",
      details: "",
      reporter_ip: "203.0.113.7",
    }),
    fakeDeps(),
  );

  assertEquals(await response.json(), {
    outcome: "invalid",
    message: "an intimate image Report needs its declarations",
  });
});

Deno.test("an intimate image Report is always about one Entry, by someone it names", async () => {
  const base = {
    kind: "intimate_image",
    token: TOKEN,
    entry_id: ENTRY_ID,
    subject_role: "subject",
    declared: true,
    email: "me@example.com",
    details: "",
    reporter_ip: "203.0.113.7",
  };
  for (const body of [{ ...base, entry_id: null }, { ...base, subject_role: "friend" }, { ...base, declared: "yes" }]) {
    const response = await handleSubmitWebReportRequest(postRequest(body), fakeDeps());
    assertEquals(response.status, 400, JSON.stringify(body));
  }
});
