-- Run with: supabase test db
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(8);

INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES
 ('a1100000-0000-4000-8000-000000000001','authenticated','authenticated',
  'lifecycle-oldest@example.invalid','',now(),'{}','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000002','authenticated','authenticated',
  'lifecycle-subscribed@example.invalid','',now(),'{}','{}',now(),now());

INSERT INTO public.trades(id,slug,name_ar)
VALUES ('a1200000-0000-4000-8000-000000000001','lifecycle-test-trade','اختبار دورة العرض');
INSERT INTO public.cities(id,slug,name_ar)
VALUES ('a1300000-0000-4000-8000-000000000001','lifecycle-test-city','اختبار دورة العرض');

INSERT INTO public.artisans(
  id,user_id,trade_id,city_id,display_name,status,free_leads_remaining,created_at
) VALUES
 ('a1400000-0000-4000-8000-000000000001',
  'a1100000-0000-4000-8000-000000000001',
  'a1200000-0000-4000-8000-000000000001',
  'a1300000-0000-4000-8000-000000000001',
  'Oldest FIFO Artisan','approved',5,now()-interval '2 days'),
 ('a1400000-0000-4000-8000-000000000002',
  'a1100000-0000-4000-8000-000000000002',
  'a1200000-0000-4000-8000-000000000001',
  'a1300000-0000-4000-8000-000000000001',
  'Subscribed Later Artisan','approved',5,now()-interval '1 day');

INSERT INTO public.subscriptions(
  artisan_id,status,price_minor,currency,starts_at,ends_at,provider_reference
) VALUES (
 'a1400000-0000-4000-8000-000000000002','active',19900,'MAD',
 now()-interval '1 day',now()+interval '29 days','test-provider-reference'
);

INSERT INTO public.requests(
  id,customer_name,customer_phone_e164,trade_id,city_id,description,status
) VALUES (
 'a1500000-0000-4000-8000-000000000001','Lifecycle Test Customer','+212600000011',
 'a1200000-0000-4000-8000-000000000001',
 'a1300000-0000-4000-8000-000000000001',
 'A sufficiently long lifecycle test request description','pending'
);

CREATE TEMP TABLE lifecycle_result(offer_id uuid);
INSERT INTO lifecycle_result
SELECT app_private.dispatch_verified_request('a1500000-0000-4000-8000-000000000001');

SELECT is(
 (SELECT artisan_id FROM public.lead_offers WHERE id=(SELECT offer_id FROM lifecycle_result)),
 'a1400000-0000-4000-8000-000000000001'::uuid,
 'FIFO wins over subscription status; active subscription grants no dispatch priority'
);

SELECT is(
 (SELECT expires_at-offered_at FROM public.lead_offers WHERE id=(SELECT offer_id FROM lifecycle_result)),
 interval '25 minutes',
 'new offer expires exactly 25 minutes after offered_at'
);

SELECT is(
 ((SELECT payload->>'expires_at' FROM public.notification_jobs
  WHERE idempotency_key='lead-offer:'||(SELECT offer_id::text FROM lifecycle_result))::timestamptz),
 (SELECT expires_at FROM public.lead_offers WHERE id=(SELECT offer_id FROM lifecycle_result)),
 'notification and offer share the same authoritative expiry timestamp'
);

-- Move both timestamps together so the row remains valid under
-- CHECK (expires_at > offered_at), while making the offer unambiguously due.
UPDATE public.lead_offers AS lo
SET offered_at = t.due_at - interval '26 minutes',
    expires_at = t.due_at
FROM (SELECT clock_timestamp() - interval '1 second' AS due_at) AS t
WHERE lo.id=(SELECT offer_id FROM lifecycle_result);

SELECT is(
 app_private.expire_due_lead_offers(),
 1,
 'expiry worker processes the due offer exactly once'
);

SELECT is(
 app_private.expire_due_lead_offers(),
 0,
 'a second expiry-worker pass is idempotent and processes no offer again'
);

SELECT is(
 (SELECT status FROM public.lead_offers WHERE id=(SELECT offer_id FROM lifecycle_result)),
 'expired',
 'expiry worker closes the due offer'
);

SELECT is(
 (SELECT artisan_id FROM public.lead_offers
  WHERE request_id='a1500000-0000-4000-8000-000000000001'
    AND status='offered'),
 'a1400000-0000-4000-8000-000000000002'::uuid,
 'expiry dispatches the next eligible artisan'
);

SELECT is(
 (SELECT count(*) FROM public.artisans
  WHERE id IN ('a1400000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000002')
    AND free_leads_remaining = 5),
 2::bigint,
 'dispatch and expiry do not consume free quota for either artisan'
);

SELECT * FROM finish();
ROLLBACK;
