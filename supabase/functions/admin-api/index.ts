import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Content-Type": "application/json",
};

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: cors });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "GET" && req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization");
  if (!url || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) {
    return reply(401, { error: "unauthorized" });
  }

  // Validate the presented JWT with Auth; never trust client-supplied identity/role fields.
  const token = authorization.slice(7);
  const authClient = createClient(url, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  const user = authData.user;
  if (authError || !user || !user.email || user.email_confirmed_at == null) {
    return reply(401, { error: "verified_session_required" });
  }

  const callerClient = createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: isAdmin, error: membershipError } = await callerClient.rpc("is_current_user_admin");
  if (membershipError) return reply(503, { error: "authorization_unavailable" });
  if (isAdmin !== true) return reply(403, { error: "admin_access_required" });

  const db = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  const urlObj = new URL(req.url);
  const action = req.method === "GET" ? urlObj.searchParams.get("action") : null;
  const body = req.method === "POST" ? await req.json().catch(() => ({})) : {};
  const requestedAction = action ?? body.action;
  const limit = Math.min(Math.max(Number(urlObj.searchParams.get("limit") ?? body.limit ?? 25), 1), 100);
  const offset = Math.max(Number(urlObj.searchParams.get("offset") ?? body.offset ?? 0), 0);

  try {
    if (req.method === "GET") {
      if (requestedAction === "artisans") {
        const { data, error, count } = await db.from("artisans")
          .select("id,user_id,display_name,phone,city_id,trade_id,status,verification_level,created_at,updated_at", { count: "exact" })
          .order("created_at", { ascending: false }).range(offset, offset + limit - 1);
        if (error) throw error;
        return reply(200, { data, count, limit, offset });
      }
      if (requestedAction === "requests") {
        const { data, error, count } = await db.from("requests")
          .select("id,request_reference,customer_name,customer_phone_e164,description,city_id,neighborhood_id,trade_id,status,created_at,updated_at", { count: "exact" })
          .order("created_at", { ascending: false }).range(offset, offset + limit - 1);
        if (error) throw error;
        return reply(200, { data, count, limit, offset });
      }
      if (requestedAction === "disputes") {
        const { data, error, count } = await db.from("disputes")
          .select("id,artisan_id,request_id,original_ledger_id,status,reason,admin_decision,created_at,resolved_at", { count: "exact" })
          .order("created_at", { ascending: false }).range(offset, offset + limit - 1);
        if (error) throw error;
        return reply(200, { data, count, limit, offset });
      }
      if (requestedAction === "audit") {
        const { data, error, count } = await db.from("admin_actions")
          .select("id,admin_user_id,action_type,target_type,target_id,reason,metadata,created_at", { count: "exact" })
          .order("created_at", { ascending: false }).range(offset, offset + limit - 1);
        if (error) throw error;
        return reply(200, { data, count, limit, offset });
      }
      return reply(400, { error: "unknown_action" });
    }

    if (requestedAction === "review_artisan") {
      const { artisan_id, new_status, verification_level, reason } = body;
      if (!artisan_id || !["approved", "rejected", "suspended"].includes(new_status) ||
          !["unverified", "basic", "verified"].includes(verification_level) ||
          typeof reason !== "string" || reason.trim().length < 5 || reason.length > 1000) {
        return reply(400, { error: "invalid_review_input" });
      }
      const { error } = await db.rpc("review_artisan", {
        p_artisan_id: artisan_id, p_new_status: new_status,
        p_verification_level: verification_level, p_admin_user_id: user.id,
        p_reason: reason.trim(),
      });
      if (error) throw error;
      return reply(200, { ok: true, actor: user.id });
    }

    if (requestedAction === "resolve_dispute") {
      const { dispute_id, decision, notes } = body;
      if (!dispute_id || !["approved", "rejected"].includes(decision) ||
          typeof notes !== "string" || notes.trim().length < 5 || notes.length > 2000) {
        return reply(400, { error: "invalid_dispute_input" });
      }
      const { error } = await db.rpc("resolve_dispute", {
        p_dispute_id: dispute_id, p_decision: decision,
        p_admin_user_id: user.id, p_admin_notes: notes.trim(),
      });
      if (error) throw error;
      return reply(200, { ok: true, actor: user.id });
    }

    return reply(400, { error: "unknown_action" });
  } catch (error) {
    console.error("admin-api operation failed", { action: requestedAction, message: String(error) });
    return reply(400, { error: "admin_operation_failed" });
  }
});
