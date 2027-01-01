BEGIN;
SELECT plan(23);

INSERT INTO public.notification_jobs(id,recipient_phone_e164,event_type,payload,idempotency_key)
VALUES ('b2100000-0000-4000-8000-000000000001','+212600000001','test_notification','{}','p2a-test-success');
CREATE TEMP TABLE p2a_claim_one AS SELECT * FROM public.claim_notification_jobs(1,90);

SELECT is((SELECT count(*)::integer FROM p2a_claim_one),1,'claim reserves one eligible job');
SELECT is((SELECT status FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000001'),'processing','claimed job enters processing');
SELECT ok((SELECT lease_token IS NOT NULL AND lease_expires_at>clock_timestamp() FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000001'),'claim creates lease token and expiry');
SELECT is((SELECT count(*)::integer FROM public.claim_notification_jobs(1,90)),0,'live lease prevents a second claim');
SELECT is(public.complete_notification_job('b2100000-0000-4000-8000-000000000001',(SELECT lease_token FROM p2a_claim_one),'wamid.p2a.success'),true,'current lease completes job');
SELECT is((SELECT status FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000001'),'sent','successful completion records sent');
SELECT is((SELECT provider_message_id FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000001'),'wamid.p2a.success','provider receipt is persisted');

INSERT INTO public.notification_jobs(id,recipient_phone_e164,event_type,payload,idempotency_key,max_attempts)
VALUES ('b2100000-0000-4000-8000-000000000002','+212600000002','test_notification','{}','p2a-test-retry',2);
CREATE TEMP TABLE p2a_retry_one AS SELECT * FROM public.claim_notification_jobs(1,90);
SELECT is(public.fail_notification_job('b2100000-0000-4000-8000-000000000002',(SELECT lease_token FROM p2a_retry_one),'provider_timeout',true),'pending','retryable failure returns to pending');
SELECT is((SELECT attempts FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000002'),1,'claim increments attempts once');
SELECT ok((SELECT available_at>clock_timestamp() FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000002'),'retry is delayed with backoff');
UPDATE public.notification_jobs SET available_at=clock_timestamp()-interval '1 second' WHERE id='b2100000-0000-4000-8000-000000000002';
CREATE TEMP TABLE p2a_retry_two AS SELECT * FROM public.claim_notification_jobs(1,90);
SELECT is((SELECT attempts FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000002'),2,'retry increments attempts to maximum');
SELECT is(public.fail_notification_job('b2100000-0000-4000-8000-000000000002',(SELECT lease_token FROM p2a_retry_two),'provider_rejected',true),'failed','exhausted retry becomes terminal failed');
SELECT is((SELECT last_error_code FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000002'),'provider_rejected','only bounded machine error code is stored');

INSERT INTO public.notification_jobs(id,recipient_phone_e164,event_type,payload,idempotency_key)
VALUES ('b2100000-0000-4000-8000-000000000003','+212600000003','test_notification','{}','p2a-test-lease-recovery');
CREATE TEMP TABLE p2a_lease_old AS SELECT * FROM public.claim_notification_jobs(1,90);
SELECT is((SELECT count(*)::integer FROM p2a_lease_old),1,'lease recovery fixture is claimed');
UPDATE public.notification_jobs SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE id='b2100000-0000-4000-8000-000000000003';
CREATE TEMP TABLE p2a_lease_new AS SELECT * FROM public.claim_notification_jobs(1,90);
SELECT ok((SELECT lease_token FROM p2a_lease_new) IS DISTINCT FROM (SELECT lease_token FROM p2a_lease_old),'expired lease receives a new fencing token');
SELECT is((SELECT attempts FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000003'),2,'lease recovery increments attempts');
SELECT is(public.complete_notification_job('b2100000-0000-4000-8000-000000000003',(SELECT lease_token FROM p2a_lease_old),'wamid.stale'),false,'stale worker cannot complete reclaimed job');
SELECT is(public.complete_notification_job('b2100000-0000-4000-8000-000000000003',(SELECT lease_token FROM p2a_lease_new),'wamid.current'),true,'current lease owner completes reclaimed job');

INSERT INTO public.notification_jobs(id,recipient_phone_e164,event_type,payload,idempotency_key)
VALUES ('b2100000-0000-4000-8000-000000000004','+212600000004','test_notification','{}','p2a-test-cancel');
CREATE TEMP TABLE p2a_cancel_claim AS SELECT * FROM public.claim_notification_jobs(1,90);
SELECT is(public.cancel_notification_job('b2100000-0000-4000-8000-000000000004',(SELECT lease_token FROM p2a_cancel_claim),'offer_not_actionable'),true,'non-actionable notification can be cancelled');
SELECT is((SELECT status FROM public.notification_jobs WHERE id='b2100000-0000-4000-8000-000000000004'),'cancelled','cancelled job is not retried');

SELECT ok(NOT has_function_privilege('anon','public.claim_notification_jobs(integer,integer)','EXECUTE'),'anon cannot claim jobs');
SELECT ok(NOT has_function_privilege('authenticated','public.claim_notification_jobs(integer,integer)','EXECUTE'),'authenticated cannot claim jobs');
SELECT ok(has_function_privilege('service_role','public.claim_notification_jobs(integer,integer)','EXECUTE'),'service_role can claim jobs');

SELECT * FROM finish();
ROLLBACK;
