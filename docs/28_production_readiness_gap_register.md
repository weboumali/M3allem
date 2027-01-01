# M3allem Production Readiness Gap Register

**Assessment date:** 2027-01-01  
**Baseline:** `main` at `767d83f0ff2bc02aaa23411f77cec2c5e4a0379d`

This register tracks gaps identified by the initial Production Readiness Assessment. Status values describe evidence available at assessment time, not assumptions.

## Priority definitions

- **P0 — Launch blocker:** must be closed before public production launch.
- **P1 — High:** must be closed before the related feature is enabled for real users; may be excluded from a deliberately limited launch only through an explicit risk decision.
- **P2 — Improvement:** should be addressed before scale or as part of maintenance, without silently changing product rules.

## Latest evidence pointer

The latest hosted recheck is recorded in [docs/29_hosted_verification_addendum.md](29_hosted_verification_addendum.md). P1-A repeated CI assertions passed in Run 84 and PR #17 is merged. P1-C remains unverified end-to-end because no intended confirmed Auth admin account was present at the last check; hosted RLS/grants hardening is applied. P2-A core is merged in PR #23 and deployed, but provider delivery and worker scheduling remain disabled.

## Gap register

| ID | Gap / required outcome | Priority | Current status | Closure evidence |
|---|---|---:|---|---|
| PRA-01 | Reconcile docs with hosted state: admin migration is recorded as applied and `admin-api` is ACTIVE, contrary to earlier notes | P0 | CLOSED | PR #19 and docs/29 reconcile hosted migration, function and Auth evidence |
| PRA-02 | Fully review admin membership table grants, schema access, RLS posture and ownership | P0 | CLOSED FOR TABLE ACCESS | Hosted SQL confirms RLS enabled, no anon/authenticated table SELECT, service_role SELECT only; no-policy deny-by-default is intentional and documented |
| PRA-03 | Verify hosted JWT claims and admin membership behavior for confirmed, unconfirmed, missing, disabled and non-admin accounts | P0 | Open | Automated integration tests against a safe test environment and verified claim evidence |
| PRA-04 | Review private admin mutation functions for actor trust, atomicity, audit/history writes and replay safety | P0 | Open | Function definitions reviewed; transaction tests prove state and audit/history are committed or rolled back together |
| PRA-05 | Prove Admin API denies unauthorized access and protects customer PII | P0 | Open | E2E/API tests for no token, invalid token, non-admin, unverified user, disabled membership and allowed admin; response projection review |
| PRA-06 | Confirm an intended administrator can actually authenticate; no account creation or role grant is implied by this assessment | P0 | Open | Explicitly approved admin identity, confirmed Auth account, successful least-privilege login test and audit evidence |
| PRA-07 | Establish backup/PITR configuration and perform a documented isolated restore drill | P0 | Open | Backup configuration evidence, restore log, integrity checks, measured RPO/RTO |
| PRA-08 | Establish operational monitoring, actionable alerts and incident runbooks | P0 | Open | Dashboards/alerts for DB, Auth, Edge Functions, cron, queue and provider errors; alert test and on-call procedure |
| PRA-09 | Independent security review and remediation of critical/high findings | P0 | Open | Independent report, remediation PRs, retest evidence and explicit residual-risk acceptance |
| PRA-10 | Implement notification worker with atomic claim, idempotency, retry/backoff, terminal failures and metrics | P1 | CORE IMPLEMENTED / DEPLOYED — NOT OPERATIONALLY ENABLED | PR #23 merged; hosted migration applied; Edge Function ACTIVE; CI worker tests pass. Remaining: Meta template approval, secrets, safe Cron schedule, test-recipient delivery, queue/provider telemetry and alert test |
| PRA-11 | Validate WhatsApp OTP with real provider and Supabase Auth hook configuration | P1 | Integration deployed; live validation unproven | Test phone delivery and verification; expiry/resend/rate-limit/provider-failure evidence; approved template/config validation |
| PRA-12 | Review duplicate active-assignment partial indexes | P2 | Duplicate definitions observed | Migration history reviewed; safe cleanup migration and regression tests if redundant |
| PRA-13 | Broaden production-like concurrency/load and failure testing | P1 | PARTIAL — Run 84 repeated CI PASS | Run 84: three cycles, 32/32 dispatch, one-open-offer constraint, sequential FIFO; still needs production-like load envelope, contention fairness/starvation, failure injection and explicit SLO thresholds |

## Dependencies and sequencing

1. Close PRA-03 to PRA-06 before enabling or relying on the admin console for live operations; PRA-01 and PRA-02 are closed on hosted evidence.
2. Close PRA-07 and PRA-08 before public launch.
3. Complete PRA-10 before depending on asynchronous notifications in live workflows.
4. Complete PRA-11 before enabling WhatsApp as an authentication delivery channel. If WhatsApp is excluded from launch, document the alternative and the exclusion.
5. Complete PRA-09 before public launch.
6. Address PRA-12 only after confirming migration history and expected index semantics.
7. Use PRA-13 to validate the operating envelope and capacity assumptions.

## Decision record

**Current decision: NO-GO for public production launch.**

The decision can be revisited when all P0 rows are closed and all P1 rows relevant to the intended launch scope are closed or explicitly excluded through a documented risk decision.

## Evidence updates

For every closure, record:
- PR/commit or change reference.
- Environment and date tested.
- Exact test or operational evidence.
- Result and any limitations.
- Reviewer/owner.
- Residual risk and follow-up, if any.

Do not mark a gap complete based only on code presence or a passing unrelated CI job.

## Evidence correction — 2027-01-01

This correction supersedes stale P2-A and P1-A descriptions above:

- **P1-A:** PR #17 is merged; Run 84 passed all four jobs and three independent concurrency cycles. This closes the defined P1-A harness assertions, not production capacity, long-duration fairness, or starvation.
- **P2-A:** PR #23 is merged. The worker migration is recorded on hosted Supabase, the notification-worker Edge Function is ACTIVE, and pg_net 0.20.4 is installed in extensions. There is no notification-worker Cron job, no configured/verified Meta template, and no real message delivery evidence. PRA-10 therefore remains partial and must not be marked closed.
- **P1-C:** RLS is enabled on app_private.admin_memberships with no policies by design; direct anon/authenticated table reads are denied. The actual admin Auth journey and authorization E2E remain open.
- **Launch decision:** NO-GO remains unchanged. The current hosted evidence and limitations are in [docs/29_hosted_verification_addendum.md](29_hosted_verification_addendum.md).
