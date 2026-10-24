// Real `SubmitWebReportDeps` recorders backed by supabase-js as service_role: the only role
// `submit_web_share_link_report`, `submit_web_profile_report` and `submit_web_intimate_image_report`
// answer. The handler has already
// checked the Worker's secret; these only carry the Report through.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.117.2";
import type { ReportOutcome, SubmitWebReportDeps } from "./handler.ts";

/** A recording RPC's answer as an outcome: an id, null for a Report a limit dropped, 'CT010' for a
 * Share Link, Entry or Handle that reaches nothing, or 'CT014' for an input it can't accept. */
function toOutcome(
  rpc: string,
  data: unknown,
  error: { code?: string; message: string } | null,
): ReportOutcome {
  if (error?.code === "CT010") return { kind: "dead_link" };
  if (error?.code === "CT014") return { kind: "invalid", message: error.message };
  if (error) throw new Error(`failed to call ${rpc}: ${error.message}`);
  return data === null
    ? { kind: "dropped" }
    : { kind: "recorded", reportId: data as string };
}

export function makeRecordShareLinkReport(
  admin: SupabaseClient,
): SubmitWebReportDeps["recordShareLinkReport"] {
  return async (report) => {
    const { data, error } = await admin.rpc("submit_web_share_link_report", {
      p_token: report.token,
      p_entry_id: report.entryId,
      p_category: report.category,
      p_details: report.details,
      p_reporter_ip: report.reporterIp,
    });
    return toOutcome("submit_web_share_link_report", data, error);
  };
}

export function makeRecordProfileReport(
  admin: SupabaseClient,
): SubmitWebReportDeps["recordProfileReport"] {
  return async (report) => {
    const { data, error } = await admin.rpc("submit_web_profile_report", {
      p_handle: report.handle,
      p_category: report.category,
      p_details: report.details,
      p_reporter_ip: report.reporterIp,
    });
    return toOutcome("submit_web_profile_report", data, error);
  };
}

export function makeRecordIntimateImageReport(
  admin: SupabaseClient,
): SubmitWebReportDeps["recordIntimateImageReport"] {
  return async (report) => {
    const { data, error } = await admin.rpc("submit_web_intimate_image_report", {
      p_token: report.token,
      p_entry_id: report.entryId,
      p_subject_role: report.subjectRole,
      p_declared: report.declared,
      p_email: report.email,
      p_details: report.details,
      p_reporter_ip: report.reporterIp,
    });
    return toOutcome("submit_web_intimate_image_report", data, error);
  };
}
