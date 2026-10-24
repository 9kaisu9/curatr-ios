// Entry point: wires the real Supabase lookups, Reports and Photo signing into `handleShareLinkRequest` and
// serves it. Deliberately the thinnest possible glue, mirroring the Edge Functions' index.ts.
import { handleShareLinkRequest } from "./handler.ts";
import {
  makeAddReportEmail,
  makeLoadProfile,
  makeOpenShareLink,
  makeSignPhotoUrls,
  makeSubmitIntimateImageReport,
  makeSubmitProfileReport,
  makeSubmitReport,
} from "./supabase.ts";

interface Env {
  /** Secrets (`wrangler secret put`, or `.dev.vars` locally): the Supabase project to read. */
  SUPABASE_URL: string;
  SUPABASE_PUBLISHABLE_KEY: string;
  /** Secrets: the key Report forms' tokens are signed with, known to this Worker alone -- unset,
   * every Report is dropped -- and the one `submit-web-report` knows the Worker by (ADR-0011) --
   * unset or mismatched, every Report is the error page. */
  REPORT_FORM_SECRET?: string;
  WORKER_REPORT_SECRET?: string;
  /** Vars (wrangler.toml). Empty until Curatr has an App Store listing. */
  APP_STORE_ID: string;
  /** Vars (wrangler.toml): `<Team ID>.<bundle id>`. */
  APPLE_APP_ID: string;
  /** Vars (wrangler.toml): the Watch link's subdomain, `https://app.getcuratr.app`. Empty until #35. */
  APP_LINK_ORIGIN: string;
}

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    const supabase = {
      supabaseUrl: env.SUPABASE_URL,
      publishableKey: env.SUPABASE_PUBLISHABLE_KEY,
    };
    const workerReportSecret = env.WORKER_REPORT_SECRET ?? "";
    return handleShareLinkRequest(request, {
      openShareLink: makeOpenShareLink(supabase),
      loadProfile: makeLoadProfile(supabase),
      signPhotoUrls: makeSignPhotoUrls(supabase),
      submitReport: makeSubmitReport(supabase, workerReportSecret),
      submitProfileReport: makeSubmitProfileReport(
        supabase,
        workerReportSecret,
      ),
      submitIntimateImageReport: makeSubmitIntimateImageReport(
        supabase,
        workerReportSecret,
      ),
      addReportEmail: makeAddReportEmail(supabase),
      reportFormSecret: env.REPORT_FORM_SECRET ?? "",
      now: () => new Date(),
      photoOrigin: new URL(env.SUPABASE_URL).origin,
      appStoreId: env.APP_STORE_ID || null,
      appleAppId: env.APPLE_APP_ID,
      // Normalised, so a trailing slash in wrangler.toml can't stop the handler recognising it.
      appLinkOrigin: env.APP_LINK_ORIGIN
        ? new URL(env.APP_LINK_ORIGIN).origin
        : null,
    });
  },
};
