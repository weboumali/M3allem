# M3allem Production Readiness Assessment

**Assessment date:** 2027-01-01  
**Repository baseline:** `main` at `767d83f0ff2bc02aaa23411f77cec2c5e4a0379d` (PR #11 squash merge)  
**Supabase project:** `svmmvvpnsldkaezkiztr`  
**Scope:** Read-only review of repository state, selected hosted Supabase metadata/catalog, deployed Edge Function metadata and source, and available CI evidence.

## Latest revalidation pointer

The hosted P1-C and P2-A evidence was rechecked after this baseline. See [docs/29_hosted_verification_addendum.md](29_hosted_verification_addendum.md) for current membership grants, Auth account count, deployed admin-api state, notification queue schema and remaining gates. PR #18 subsequently applied the membership RLS/auth-confirmation hardening migration to hosted Supabase; a later SQL verification confirmed it. Run 84 subsequently completed the repeated P1-A CI harness. The original NO-GO decision remains in force.

## Executive decision

**Status: NO-GO for a public production launch at this assessment point.**

The platform has a substantial implemented foundation: request creation/tracking, offer lifecycle hardening, active-assignment protection, an admin API and console, and CI coverage. However, the assessment did not establish end-to-end operational readiness for notification delivery, real WhatsApp OTP, disaster recovery, monitoring/alerting, or independent security assurance.

This is a readiness decision, not a claim that the application is generally unsafe. Findings below distinguish observed facts from items that remain unverified.

## Evidence and limitations

Evidence reviewed:
- GitHub default-branch content and merged commit `767d83f`.
- CI workflow run 75 for the merge commit, reported completed/successful. This run alone is not evidence that every workflow or deployment target passed.
- Hosted Supabase migration metadata, selected catalog queries, Edge Function deployment metadata and deployed source for `admin-api` and `whatsapp-auth-hook`.
- Supabase Advisor output available during this assessment.

Limitations:
- No live customer or artisan journey was executed against production.
- No OTP was sent to a real phone as part of this assessment.
- No notification job was deliberately enqueued and observed end-to-end.
- No backup or restore drill was performed.
- No independent penetration test or external security review was performed.
- Secret values were not retrieved or disclosed. Configuration presence and correctness therefore remain unverified unless explicitly stated.
- A successful CI run does not establish production behavior, provider configuration, operational recovery, or security certification.

## Current implementation inventory

### Product and business invariants

The implementation must preserve the previously approved product rules:
- Five qualifying free opportunities.
- Consumption occurs only when an offer is accepted.
- A simulated 30 MAD financial event after free opportunities are exhausted when there is no active subscription.
- Simulated subscription: 199 MAD for 30 days, with no priority.
- FIFO dispatch; no paid priority.
- Offer expiry after 25 minutes.
- No real payment collection, real debt, customer fee, or commission.
- Disputes use admin review; ledger records are append-only.
- Supabase Auth remains the identity/session authority; WhatsApp is a delivery channel and must not be treated as proven until real integration tests pass.

No production readiness task may silently change these rules.

### Database and request lifecycle

Observed on the hosted project:
- Core public tables include requests, artisans, assignments, lead offers, disputes, history/audit-related tables, and notification jobs.
- RLS was reported enabled on the 17 public tables returned by the database inventory.
- The partial unique index `assignments_one_active_per_request` exists and enforces at most one active assignment per request for statuses `assigned` and `in_progress`.
- A second index, `assignments_one_active_per_request_idx`, has the same definition. This is redundant and should be reviewed against migration history before any removal.
- A scheduled `pg_cron` job is active every minute and invokes `public.expire_due_lead_offers()`.
- The offer lifecycle and customer journey migrations are present in the hosted migration history according to the inspection.

The scheduled expiry job is evidence of a configured database scheduler, not proof of end-to-end offer dispatch reliability or notification delivery.

### Customer journey

The merged P1-B implementation provides:
- `create_customer_request` and `track_customer_request` RPCs.
- Tracking token hashing rather than plaintext token storage.
- Restricted tracking response fields.
- Removal of direct anonymous/authenticated INSERT access to requests, with creation mediated through the RPC.

Hosted catalog inspection showed both RPCs executable by anon and authenticated roles. This is consistent with a guest customer journey but makes input validation, abuse controls, rate limiting, and data minimization important review targets.

### Admin console and authorization

Observed hosted state:
- Migration `20270101130000_p1c_admin_memberships.sql` is recorded as applied.
- `app_private.admin_memberships` exists and the inspection returned one active admin membership.
- `admin-api` is deployed and ACTIVE, with `verify_jwt=true`.
- Deployed function source validates the bearer token with Supabase Auth `getUser`, checks confirmed email, calls `is_current_user_admin()` in the caller JWT context, and only then uses a service-role client for admin data and mutations.
- The deployed admin API limits page size and selects explicit columns. The requests projection includes customer name, phone, and request description; this is sensitive data and must remain restricted to authorized administrators.
- Historical baseline note: the original `is_current_user_admin()` checked a non-standard JWT `email_verified` claim. This was superseded by migration `20270101140000_p1c_admin_membership_rls_and_auth_confirmation.sql`, which checks `auth.users.email_confirmed_at` and the active allow-list membership.
- A subsequent hosted SQL check confirmed RLS enabled on `app_private.admin_memberships`, no direct SELECT for anon/authenticated, SELECT for service_role, and `is_current_user_admin()` executable by authenticated but not anon. See docs/29 for exact evidence.
- The hosted Auth user count query returned zero. This is a point-in-time observation and should be confirmed before enabling an admin login; the active membership row alone does not prove a corresponding usable Auth account exists.
- `review_artisan` and `resolve_dispute` public wrappers were observed as non-SECURITY-DEFINER SQL wrappers, with execute privilege denied to anon and authenticated. Their private implementations and atomic audit/history effects require a full function-definition and transaction review before relying on them for live administration.

Important documentation drift:
- Earlier project notes described the admin migration and function as not yet applied/deployed.
- Hosted inspection now reports the admin migrations applied and `admin-api` active; the latest RLS/Auth-confirmation migration is recorded and verified.
- Documentation must use the observed hosted state and record when it was checked. Do not infer that the production admin journey is usable solely from deployment metadata.

Security review required before public launch:
1. Verify exact membership table grants, policies, ownership, and schema exposure.
2. Confirm the actual JWT claims generated by the hosted Auth configuration and test verified/unverified/no-membership/disabled-membership cases.
3. Confirm the active membership maps to an intended, confirmed Auth account. Do not create or grant an administrator as part of this assessment.
4. Review all private implementations of admin mutations for actor derivation, transaction atomicity, audit/history writes, and replay/idempotency behavior.
5. Test admin API negative paths and ensure sensitive request PII is never returned to non-admin callers.

### WhatsApp OTP

Observed:
- `whatsapp-auth-hook` is deployed and ACTIVE, version 3, with `verify_jwt=false`.
- Its source verifies the Supabase Auth hook signature, validates Moroccan phone number and six-digit OTP shape, and calls WhatsApp Cloud API using server-side secrets.
- The function returns provider failure responses for missing configuration, provider rejection, timeout, or network failure.

Not established:
- Whether all required production secrets are present and valid.
- Whether the WhatsApp business number, approved template, language and button parameters match the provider configuration.
- Whether the Supabase Auth SMS hook is configured to call this deployed function.
- Whether delivery, OTP verification, resend, expiry, throttling and abuse scenarios work with a real phone.

Therefore classify WhatsApp OTP as **implemented integration / real-world validation pending**, not production-proven.

### Notifications

A `notification_jobs` storage table exists. This assessment did not establish a deployed worker that reliably claims, sends, retries, deduplicates, dead-letters and observes notification jobs. A queue table alone is not a functioning notification system.

P2-A must define and test:
- Atomic job claiming and concurrency safety.
- Idempotency/deduplication.
- Retry/backoff and terminal failure handling.
- Provider delivery receipts/status where available.
- Safe payloads and secret handling.
- Queue depth, age, failure and delivery metrics/alerts.

### Backup, restore and observability

No backup/restore drill or operational monitoring evidence was established during this assessment.

Before launch:
- Confirm backup/PITR configuration, retention, and ownership.
- Define approved RPO and RTO.
- Perform and document a restore into an isolated environment.
- Verify restored data integrity and application connectivity.
- Instrument database, Edge Functions, Auth, scheduled jobs, notification queue, provider errors and latency.
- Define actionable alerts, escalation and incident runbooks.

### Security posture

Supabase Advisor reported a finding for RLS disabled on `app_private.admin_memberships`. The inspected schema privilege query showed anon lacked USAGE on `app_private`, while authenticated had USAGE. This does not by itself prove table exposure, but the combination warrants a deliberate defense-in-depth review of schema/table grants, policies, ownership, and SECURITY DEFINER access.

Do not mechanically enable RLS or change grants without validating the intended service-role and function access paths.

## CI and test evidence

Known merged milestones:
- P0 request/location and active assignment hardening (PR #5).
- P0 offer lifecycle locking and expiry/idempotency/quota tests (PR #6).
- P1-A concurrency/load test work, reported by the project owner as tested and merged.
- P1-B customer request creation and tracking (PR #10).
- P1-C admin console/API (PR #11).

The latest workflow run inspected for the PR #11 merge commit was run 75 and reported completed/successful. Historical PR #11 run 74 was previously reported with the three relevant checks successful. These results are useful evidence for the covered CI jobs only. They do not prove hosted WhatsApp, admin E2E, notification delivery, restore, production load behavior, or independent security review.

## Readiness gates

A public launch remains NO-GO until the P0 items in the gap register are closed with evidence. A controlled pilot may be considered separately only after a documented risk decision, restricted access, an operational owner, and a tested recovery path.

## Recommended execution sequence

1. Reconcile repository documentation with hosted migration and Edge Function state.
2. Complete focused admin authorization and SECURITY DEFINER review, including negative tests.
3. Implement and test the notification worker (P2-A).
4. Validate WhatsApp OTP end-to-end with real provider configuration (P2-B), or explicitly exclude WhatsApp from the launch scope and use an approved alternative.
5. Complete backup/restore and observability (P2-C).
6. Obtain an independent security review and close critical/high findings (P2-D).
7. Run a final production Go/No-Go review with evidence.

## Change control

This assessment is documentation-only. It does not apply migrations, change hosted data or privileges, create admin users, deploy functions, alter provider secrets, or change product rules. Any such action requires a separate reviewed change and explicit authorization where production impact is involved.
