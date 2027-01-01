import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

type NotificationJob = {
  job_id: string;
  lease_token: string;
  event_type: string;
  payload: Record<string, unknown>;
  recipient_phone_e164: string | null;
  artisan_display_name: string | null;
  trade_name_ar: string | null;
  city_name_ar: string | null;
  neighborhood_name_ar: string | null;
  request_reference: string | null;
  offer_is_actionable: boolean;
};

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

function constantTimeEqual(left: string, right: string): boolean {
  if (left.length !== right.length) return false;
  let mismatch = 0;
  for (let i = 0; i < left.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
}

function configured(): boolean {
  return Deno.env.get("NOTIFICATIONS_ENABLED") === "true"
    && (Deno.env.get("NOTIFICATION_WORKER_SECRET")?.length ?? 0) >= 32
    && Boolean(Deno.env.get("SUPABASE_URL"))
    && Boolean(Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"))
    && Boolean(Deno.env.get("WHATSAPP_ACCESS_TOKEN"))
    && Boolean(Deno.env.get("WHATSAPP_PHONE_NUMBER_ID"))
    && Boolean(Deno.env.get("WHATSAPP_OFFER_TEMPLATE_NAME"))
    && Boolean(Deno.env.get("WHATSAPP_OFFER_TEMPLATE_LANGUAGE"));
}

function isMoroccanMobile(phone: string): boolean {
  return /^\+212[5-7]\d{8}$/.test(phone);
}

async function sendOfferTemplate(job: NotificationJob): Promise<{ messageId: string }> {
  const token = Deno.env.get("WHATSAPP_ACCESS_TOKEN")!;
  const phoneNumberId = Deno.env.get("WHATSAPP_PHONE_NUMBER_ID")!;
  const templateName = Deno.env.get("WHATSAPP_OFFER_TEMPLATE_NAME")!;
  const language = Deno.env.get("WHATSAPP_OFFER_TEMPLATE_LANGUAGE")!;
  const graphVersion = Deno.env.get("WHATSAPP_GRAPH_API_VERSION") ?? "v27.0";

  const values = [
    job.artisan_display_name,
    job.trade_name_ar,
    job.city_name_ar,
    job.neighborhood_name_ar ?? "غير محدد",
    job.request_reference,
  ];
  if (values.some((value) => !value || value.trim().length === 0)) {
    throw Object.assign(new Error("offer_payload_incomplete"), { retryable: false, code: "offer_payload_incomplete" });
  }

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 8000);
  try {
    const response = await fetch(
      `https://graph.facebook.com/${graphVersion}/${phoneNumberId}/messages`,
      {
        method: "POST",
        signal: controller.signal,
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          recipient_type: "individual",
          to: job.recipient_phone_e164!.replace(/^\+/, ""),
          type: "template",
          template: {
            name: templateName,
            language: { code: language },
            components: [{
              type: "body",
              parameters: values.map((value) => ({ type: "text", text: value! })),
            }],
          },
        }),
      },
    );

    if (!response.ok) {
      const retryable = response.status === 408 || response.status === 429 || response.status >= 500;
      throw Object.assign(new Error("whatsapp_provider_rejected"), {
        retryable,
        code: retryable ? "provider_temporary_error" : "provider_rejected",
      });
    }

    const result = await response.json().catch(() => ({}));
    const messageId = result?.messages?.[0]?.id;
    if (typeof messageId !== "string" || messageId.length === 0) {
      throw Object.assign(new Error("provider_receipt_missing"), {
        retryable: true,
        code: "provider_receipt_missing",
      });
    }
    return { messageId };
  } catch (error) {
    if (error instanceof Error && "code" in error) throw error;
    throw Object.assign(new Error("provider_network_error"), {
      retryable: true,
      code: error instanceof Error && error.name === "AbortError" ? "provider_timeout" : "provider_network_error",
    });
  } finally {
    clearTimeout(timeout);
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const expectedSecret = Deno.env.get("NOTIFICATION_WORKER_SECRET");
  const suppliedSecret = req.headers.get("x-worker-secret") ?? "";
  if (!expectedSecret || expectedSecret.length < 32 || !constantTimeEqual(suppliedSecret, expectedSecret)) {
    return json({ error: "unauthorized" }, 401);
  }

  // Fail closed before claiming any work. This keeps the queue intact until Meta
  // approves the Arabic template and the operator explicitly enables delivery.
  if (!configured()) {
    return json({ status: "disabled", reason: "provider_not_configured", claimed: 0, sent: 0 }, 503);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const db = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await db.rpc("claim_notification_jobs", {
    p_limit: 10,
    p_lease_seconds: 90,
  });
  if (error) {
    console.error("notification_worker_claim_failed");
    return json({ error: "queue_unavailable" }, 503);
  }

  const jobs = (data ?? []) as NotificationJob[];
  let sent = 0;
  let retried = 0;
  let failed = 0;
  let cancelled = 0;
  let stale = 0;

  for (const job of jobs) {
    if (job.event_type !== "lead_offer_created") {
      const { data: status } = await db.rpc("fail_notification_job", {
        p_job_id: job.job_id,
        p_lease_token: job.lease_token,
        p_error_code: "unsupported_event_type",
        p_retryable: false,
      });
      if (status === "failed") failed++;
      continue;
    }

    if (!job.offer_is_actionable) {
      const { data: didCancel } = await db.rpc("cancel_notification_job", {
        p_job_id: job.job_id,
        p_lease_token: job.lease_token,
        p_reason_code: "offer_not_actionable",
      });
      if (didCancel === true) cancelled++;
      else stale++;
      continue;
    }

    if (!job.recipient_phone_e164 || !isMoroccanMobile(job.recipient_phone_e164)) {
      const { data: status } = await db.rpc("fail_notification_job", {
        p_job_id: job.job_id,
        p_lease_token: job.lease_token,
        p_error_code: "recipient_phone_invalid",
        p_retryable: false,
      });
      if (status === "failed") failed++;
      continue;
    }

    try {
      const receipt = await sendOfferTemplate(job);
      const { data: completed } = await db.rpc("complete_notification_job", {
        p_job_id: job.job_id,
        p_lease_token: job.lease_token,
        p_provider_message_id: receipt.messageId,
      });
      if (completed === true) sent++;
      else stale++;
    } catch (error) {
      const code = error && typeof error === "object" && "code" in error
        ? String((error as { code: unknown }).code)
        : "provider_network_error";
      const retryable = error && typeof error === "object" && "retryable" in error
        ? Boolean((error as { retryable: unknown }).retryable)
        : true;
      const { data: status } = await db.rpc("fail_notification_job", {
        p_job_id: job.job_id,
        p_lease_token: job.lease_token,
        p_error_code: /^[a-z0-9_]{1,64}$/.test(code) ? code : "provider_error",
        p_retryable: retryable,
      });
      if (status === "pending") retried++;
      else if (status === "failed") failed++;
      else stale++;
    }
  }

  console.log("notification_worker_batch_complete", {
    claimed: jobs.length, sent, retried, failed, cancelled, stale,
  });
  return json({ status: "processed", claimed: jobs.length, sent, retried, failed, cancelled, stale });
});
