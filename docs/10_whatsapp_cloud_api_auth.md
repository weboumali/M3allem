# WhatsApp Cloud API for Supabase Phone OTP

This integration replaces Supabase Auth's default SMS delivery with a signed Send SMS Auth Hook that sends the Auth-generated OTP through Meta WhatsApp Cloud API. Supabase Auth remains responsible for generating, expiring, rate-limiting and verifying the OTP and issuing the session. The Edge Function never creates or verifies OTPs itself.

## Architecture

Browser → Supabase Auth signInWithOtp(phone) → signed Send SMS Hook → Supabase Edge Function → Meta WhatsApp Cloud API authentication template → WhatsApp

The browser still calls signInWithOtp({ phone, options: { channel: 'sms' } }): sms is the Supabase Auth delivery event that triggers the custom Send SMS Hook. The hook replaces the delivery transport with WhatsApp; the recipient does not receive an SMS.

## Free development setup in Meta

1. Sign in to Meta for Developers and create an app using the WhatsApp use case.
2. Open WhatsApp → API Setup / Getting Started. Meta provisions a test WhatsApp Business Account and a test sender number.
3. Add your own WhatsApp number as an allowed test recipient. The test sender only works with configured recipients.
4. Copy the temporary access token, Phone Number ID and WABA ID from the setup panel. Keep them out of GitHub and the browser.
5. Create an Authentication template with a COPY_CODE OTP button (instructions below). Confirm that Meta approves it before trying to send OTPs. Keep the template's displayed expiry aligned with Supabase Auth's configured OTP expiry (default 60 seconds).
6. Test against your own allowed recipient only. Meta's test resources are for development, not customer production traffic.

References:
- https://developers.facebook.com/documentation/business-messaging/whatsapp/overview/
- https://developers.facebook.com/docs/whatsapp/cloud-api/guides/send-message-templates/
- https://developers.facebook.com/docs/graph-api/reference/whats-app-business-account/message_templates/

## Authentication template

Create an Authentication template in WhatsApp Manager or through the WABA /message_templates endpoint. For this project, choose Arabic as the template language when creating it, then copy the exact language code Meta returns. The template name and language are deployment configuration, not hard-coded brand identity. Recommended copy-code template structure:

~~~json
{
  "name": "<approved_template_name>",
  "language": "<exact_meta_language_code>",
  "category": "AUTHENTICATION",
  "components": [
    { "type": "BODY", "add_security_recommendation": true },
    { "type": "FOOTER", "code_expiration_minutes": 1 },
    {
      "type": "BUTTONS",
      "buttons": [
        { "type": "OTP", "otp_type": "COPY_CODE", "text": "Copy Code" }
      ]
    }
  ]
}
~~~

Meta must approve the template. The function sends the OTP as both the body parameter and the copy-code button parameter. It fails closed if either template setting is missing; no fallback brand name or language is assumed. The template footer is set to 1 minute to match Supabase Auth's default 60-second OTP expiry; if you change Supabase's OTP expiry, change the template footer to match. Use the exact template language selected in Meta.

## Deployed Edge Function

Function name: whatsapp-auth-hook

- JWT verification is disabled at the gateway because Supabase Auth calls this endpoint server-to-server. The function authenticates every request using the Standard Webhooks signature from Supabase Auth.
- The function validates the Moroccan E.164 phone and six-digit OTP.
- It never logs the OTP, phone number, access token, or raw webhook payload.
- It fails closed when secrets are absent, signatures are invalid, or Meta rejects delivery.

## Required secrets

Set these in Supabase Dashboard → Edge Functions → Secrets (or securely via Supabase CLI). Never commit them:

| Secret | Value |
|---|---|
| SEND_SMS_HOOK_SECRET | Exact signing secret generated when configuring the Send SMS Auth Hook (format v1,whsec_...) |
| WHATSAPP_ACCESS_TOKEN | Meta access token; use a long-lived system-user token for production |
| WHATSAPP_PHONE_NUMBER_ID | Meta WhatsApp sender Phone Number ID |
| WHATSAPP_TEMPLATE_NAME | Exact approved Arabic Authentication template name in Meta |
| WHATSAPP_TEMPLATE_LANGUAGE | Exact Arabic language code returned by Meta |
| WHATSAPP_GRAPH_API_VERSION | Currently supported Graph API version (default in code: v27.0) |

## Configure the Supabase Auth Hook

In Supabase Dashboard → Authentication → Hooks → Send SMS:

1. Enable the Send SMS Hook.
2. Select HTTP endpoint.
3. Set the endpoint to https://svmmvvpnsldkaezkiztr.supabase.co/functions/v1/whatsapp-auth-hook.
4. Generate/copy the signing secret. Store the same value as SEND_SMS_HOOK_SECRET in Edge Function secrets.
5. Save and verify the hook configuration.
6. In Authentication → Sign In / Providers → Phone, enable Phone sign-in and keep phone auto-confirm disabled. Do not enable automatic confirmation because that would bypass OTP delivery.

## Hook timeout and delivery reliability

Supabase HTTP Auth Hooks have a 5-second execution deadline. The Edge Function limits the Meta API request to 3.5 seconds so the Auth request has time to return cleanly. If Meta is slow or unavailable, the hook returns an error and Auth does not pretend the code was delivered; users can retry after the configured rate limit. Do not increase this timeout beyond the Auth Hook deadline.

## Test sequence

1. Ensure the Meta test sender has your recipient number on its allowlist.
2. Ensure the Authentication template is approved and the exact template name/language match the function secrets.
3. Ensure all Edge Function secrets exist and the Auth Send SMS Hook is enabled.
4. From the artisan registration UI, request a code using your own allowed Moroccan test number.
5. Confirm a WhatsApp message arrives from the Meta test sender.
6. Enter the code. Supabase Auth verifies it; a valid session appears and only then does the artisan profile form unlock.
7. Try a wrong code and an expired code; both must fail. Try requesting again before the rate limit; it must be throttled.
8. Inspect Edge Function and Auth logs. Logs must not contain OTPs, full phone numbers, access tokens or raw hook payloads.

## Production transition

- Create/verify the Meta business portfolio and register a dedicated business number for WhatsApp Cloud API.
- Generate a least-privilege system-user token with whatsapp_business_messaging (and management permission only where needed).
- Configure approved authentication templates in required languages.
- Replace test credentials with production secrets; do not change the frontend Auth flow.
- Configure Supabase CAPTCHA and OTP request limits; review delivery failure monitoring and Meta message pricing for Morocco.
- Test real delivery on multiple Moroccan mobile networks before launch.
- Do not switch the test number into production or expose Meta credentials to clients.

## Important limitations

- Meta test sender and test recipients are for development; they do not make production authentication messages free.
- WhatsApp Authentication templates are subject to Meta approval and per-delivered-message pricing according to destination and category. The integration does not bypass Meta billing.
- This project integration is Morocco-only by design (+212[5-7]XXXXXXXX).
- The Supabase Send SMS Hook is the custom channel bridge; Supabase Auth continues to own the OTP and session lifecycle.
- No test message has been sent yet: Meta credentials, test recipient allowlist, approved template, Edge Function secrets and Auth Hook dashboard configuration must first be supplied by the project owner.
