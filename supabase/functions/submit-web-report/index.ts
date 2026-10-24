// Entry point: wires the real Supabase client and the Worker's shared secret into
// `handleSubmitWebReportRequest` and serves it. Deliberately the thinnest possible glue, mirroring
// sign-photo-urls/index.ts. Deployed with JWT verification off (supabase/config.toml): its one
// caller, the Worker, has no Account, and proves itself with WORKER_REPORT_SECRET instead.
import { createClient } from "npm:@supabase/supabase-js@2.117.2";
import { handleSubmitWebReportRequest } from "./handler.ts";
import {
  makeRecordIntimateImageReport,
  makeRecordProfileReport,
  makeRecordShareLinkReport,
} from "./supabase.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
// Unset refuses every request: the handler treats an empty secret as matching nothing.
const workerSecret = Deno.env.get("WORKER_REPORT_SECRET") ?? "";

const admin = createClient(supabaseUrl, serviceRoleKey);

Deno.serve((req) =>
  handleSubmitWebReportRequest(req, {
    workerSecret,
    recordShareLinkReport: makeRecordShareLinkReport(admin),
    recordProfileReport: makeRecordProfileReport(admin),
    recordIntimateImageReport: makeRecordIntimateImageReport(admin),
  })
);
