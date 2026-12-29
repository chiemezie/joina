// T032: the NIN check. The app sends { nin, consent }. This function:
//  1. starts the check as the signed-in person (start_nin_check uses their one check),
//  2. asks Dojah for the NIN record,
//  3. records the result with the service key (record_nin_result compares the
//     name, date of birth and gender with the profile and moves the account on).
// The NIN itself is never stored or logged: only a keyed hash (HMAC-SHA256 with
// NIN_HASH_KEY), so one NIN cannot verify two accounts.
//
// Secrets (Supabase > Edge Functions > Secrets):
//   DOJAH_APP_ID, DOJAH_SECRET_KEY  from Dojah > Developers > Configuration
//   NIN_HASH_KEY                    a long random value, never changed once in use
//   DOJAH_BASE_URL (optional)       https://sandbox.dojah.io (default) or https://api.dojah.io
// Until the first three are set, the app is told the check is not open yet.

import { createClient } from "npm:@supabase/supabase-js@2";
import { type NinRecord, ninHmac, readDojahEntity } from "./nin.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ result: "error" }, 405);

  const appId = Deno.env.get("DOJAH_APP_ID") ?? "";
  const secretKey = Deno.env.get("DOJAH_SECRET_KEY") ?? "";
  const hashKey = Deno.env.get("NIN_HASH_KEY") ?? "";
  const dojahUrl = (Deno.env.get("DOJAH_BASE_URL") ?? "https://sandbox.dojah.io").replace(/\/+$/, "");
  if (appId === "" || secretKey === "" || hashKey.length < 32) {
    // Nothing has been used: the screen says the check opens soon.
    return reply({ result: "not_available" });
  }

  let nin = "";
  let consent = false;
  try {
    const body = await req.json();
    nin = typeof body?.nin === "string" ? body.nin.replace(/\D/g, "") : "";
    consent = body?.consent === true;
  } catch (_) {
    // handled below
  }
  if (!/^\d{11}$/.test(nin) || !consent) return reply({ result: "invalid" }, 400);

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authHeader = req.headers.get("Authorization") ?? "";

  const asUser = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
  const { data: userData, error: userError } = await asUser.auth.getUser();
  if (userError || !userData?.user) return reply({ result: "error" }, 401);
  const userId = userData.user.id;

  // 1. Use the person's check (refused if they have none left or are at the wrong step).
  const started = await asUser.rpc("start_nin_check");
  if (started.error) {
    const msg = started.error.message ?? "";
    if (msg.includes("nin_check_limit_reached")) return reply({ result: "nin_check_limit_reached" });
    console.error("start_nin_check refused", msg);
    return reply({ result: "error" }, 400);
  }
  const consentAt = new Date().toISOString();
  const service = createClient(supabaseUrl, serviceKey);

  const giveCheckBack = async () => {
    const r = await service.rpc("end_nin_check_without_result", {
      p_user: userId, p_outcome: "provider_error", p_provider: "dojah", p_consent_given_at: consentAt,
    });
    if (r.error) console.error("could not give the check back", r.error.message);
  };

  // 2. Ask Dojah.
  let res: Response;
  try {
    res = await fetch(`${dojahUrl}/api/v1/kyc/nin?nin=${nin}`, {
      headers: { AppId: appId, Authorization: secretKey, Accept: "application/json" },
      signal: AbortSignal.timeout(20_000),
    });
  } catch (e) {
    console.error("Dojah unreachable", e instanceof Error ? e.name : "unknown");
    await giveCheckBack();
    return reply({ result: "error" }, 502);
  }

  if (res.status === 404) {
    const r = await service.rpc("end_nin_check_without_result", {
      p_user: userId, p_outcome: "nin_not_found", p_provider: "dojah", p_consent_given_at: consentAt,
    });
    if (r.error) {
      console.error("could not record nin_not_found", r.error.message);
      return reply({ result: "error" }, 500);
    }
    return reply({ result: "nin_not_found" });
  }
  if (!res.ok) {
    // 401 wrong keys, 402 wallet empty, 424 NIMC down, 429 too many: not the person's fault.
    console.error("Dojah refused", res.status);
    await giveCheckBack();
    return reply({ result: "error" }, 502);
  }

  let record: NinRecord;
  try {
    const json = await res.json();
    record = readDojahEntity(json?.entity);
  } catch (_) {
    console.error("Dojah reply unreadable");
    await giveCheckBack();
    return reply({ result: "error" }, 502);
  }

  // 3. Record the result. The database decides verified or which detail didn't match.
  const recorded = await service.rpc("record_nin_result", {
    p_user: userId,
    p_provider: "dojah",
    p_provider_reference: null,
    p_nin_hmac: await ninHmac(nin, hashKey),
    p_consent_given_at: consentAt,
    p_nin_full_name: record.fullName,
    p_nin_date_of_birth: record.dateOfBirth,
    p_nin_gender: record.gender,
  });
  if (recorded.error) {
    console.error("record_nin_result failed", recorded.error.message);
    await giveCheckBack();
    return reply({ result: "error" }, 500);
  }
  return reply({ result: recorded.data as string });
});
