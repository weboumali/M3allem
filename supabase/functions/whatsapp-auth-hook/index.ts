import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

type AuthHookEvent = {
  user?: { id?: string; phone?: string };
  sms?: { otp?: string };
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

function verifyHook(payload: string, headers: Record<string, string>, configured: string) {
  const candidates = configured.split("|").map((part) => part.trim()).filter(Boolean);
  for (const candidate of candidates) {
    const secret = candidate.replace(/^v1,whsec_/, "");
    try {
      return new Webhook(secret).verify(payload, headers) as AuthHookEvent;
    } catch {
      // Try the next active rotation secret. Never log the payload or OTP.
    }
  }
  throw new Error("Invalid webhook signature");
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const hookSecret = Deno.env.get("SEND_SMS_HOOK_SECRET");
  const accessToken = Deno.env.get("WHATSAPP_ACCESS_TOKEN");
  const phoneNumberId = Deno.env.get("WHATSAPP_PHONE_NUMBER_ID");
  const templateName = Deno.env.get("WHATSAPP_TEMPLATE_NAME")?.trim();
  const templateLanguage = Deno.env.get("WHATSAPP_TEMPLATE_LANGUAGE")?.trim();
  const graphVersion = Deno.env.get("WHATSAPP_GRAPH_API_VERSION") ?? "v27.0";

  if (!hookSecret || !accessToken || !phoneNumberId || !templateName || !templateLanguage) {
    console.error("WhatsApp Auth Hook is missing required server secrets");
    return json({ error: "provider_not_configured" }, 503);
  }

  let event: AuthHookEvent;
  try {
    const payload = await req.text();
    const headers = Object.fromEntries(req.headers.entries());
    event = verifyHook(payload, headers, hookSecret);
  } catch {
    return json({ error: "invalid_hook_signature" }, 401);
  }

  const phone = event.user?.phone ?? "";
  const otp = event.sms?.otp ?? "";

  if (!/^\+212[5-7]\d{8}$/.test(phone) || !/^\d{6}$/.test(otp)) {
    return json({ error: "invalid_phone_or_otp" }, 400);
  }

  const recipient = phone.replace(/\D/g, "");
  const endpoint = "https://graph.facebook.com/" + graphVersion + "/" + phoneNumberId + "/messages";
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 3500);

  try {
    const response = await fetch(endpoint, {
      method: "POST",
      signal: controller.signal,
      headers: {
        Authorization: "Bearer " + accessToken,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        messaging_product: "whatsapp",
        recipient_type: "individual",
        to: recipient,
        type: "template",
        template: {
          name: templateName,
          language: { code: templateLanguage },
          components: [
            { type: "body", parameters: [{ type: "text", text: otp }] },
            {
              type: "button",
              sub_type: "url",
              index: "0",
              parameters: [{ type: "text", text: otp }],
            },
          ],
        },
      }),
    });

    if (!response.ok) {
      console.error("WhatsApp Cloud API rejected an authentication template", {
        status: response.status,
      });
      return json({ error: "whatsapp_delivery_failed" }, 502);
    }
    return json({});
  } catch (error) {
    console.error("WhatsApp Cloud API request failed", {
      kind: error instanceof Error && error.name === "AbortError" ? "timeout" : "network",
    });
    return json({ error: "whatsapp_delivery_unavailable" }, 502);
  } finally {
    clearTimeout(timeout);
  }
});
