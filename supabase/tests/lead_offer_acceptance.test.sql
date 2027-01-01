-- Run with: supabase test db
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(9);

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('f8100000-0000-4000-8000-000000000001','authenticated','authenticated',
  'lead-acceptance-test@example.invalid','',now(),'{}'::jsonb,
  '{"full_name":"Lead Acceptance Test"}'::jsonb,now(),now()),
 ('f8100000-0000-4000-8000-000000000002','authenticated','authenticated',
  'lead-acceptance-competitor@example.invalid','',now(),'{}'::jsonb,
  '{"full_name":"Competing Artisan Test"}'::jsonb,now(),now());

INSERT INTO public.trades(id,slug,name_ar)
VALUES ('f8200000-0000-4000-8000-000000000001','acceptance-test-trade','اختبار قبول');
INSERT INTO public.cities(id,slug,name_ar)
VALUES ('f8300000-0000-4000-8000-000000000001','acceptance-test-city','اختبار');
INSERT INTO public.artisans(id,user_id,trade_id,city_id,display_name,status,free_leads_remaining)
VALUES
 ('f8400000-0000-4000-8000-000000000001',
  'f8100000-0000-4000-8000-000000000001',
  'f8200000-0000-4000-8000-000000000001',
  'f8300000-0000-4000-8000-000000000001',
  'Acceptance Test Artisan','approved',5),
 ('f8400000-0000-4000-8000-000000000002',
  'f8100000-0000-4000-8000-000000000002',
  'f8200000-0000-4000-8000-000000000001',
  'f8300000-0000-4000-8000-000000000001',
  'Competing Artisan Test','approved',5);
INSERT INTO public.requests(id,customer_name,customer_phone_e164,trade_id,city_id,description,status)
VALUES ('f8500000-0000-4000-8000-000000000001','Test Customer','+212600000009',
 'f8200000-0000-4000-8000-000000000001',
 'f8300000-0000-4000-8000-000000000001',
 'A sufficiently long test request description','offered');
INSERT INTO public.lead_offers(id,request_id,artisan_id)
VALUES ('f8600000-0000-4000-8000-000000000001',
 'f8500000-0000-4000-8000-000000000001',
 'f8400000-0000-4000-8000-000000000001');

CREATE TEMP TABLE acceptance_test_results(assignment_id uuid);
GRANT INSERT,SELECT ON acceptance_test_results TO authenticated;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub='f8100000-0000-4000-8000-000000000001';
SET LOCAL request.jwt.claim.role='authenticated';
INSERT INTO acceptance_test_results
SELECT public.accept_lead_offer('f8600000-0000-4000-8000-000000000001',
 'f8700000-0000-4000-8000-000000000001');
INSERT INTO acceptance_test_results
SELECT public.accept_lead_offer('f8600000-0000-4000-8000-000000000001',
 'f8700000-0000-4000-8000-000000000001');
RESET ROLE;

SELECT is((SELECT count(*)::integer FROM acceptance_test_results),2,
 'same idempotency key can be retried');
SELECT is((SELECT count(DISTINCT assignment_id)::integer FROM acceptance_test_results),1,
 'retry returns the same assignment');
SELECT is((SELECT free_leads_remaining FROM public.artisans
 WHERE id='f8400000-0000-4000-8000-000000000001'),4,
 'free quota is consumed once');
SELECT is((SELECT count(*)::integer FROM public.financial_ledger
 WHERE offer_id='f8600000-0000-4000-8000-000000000001'),1,
 'one ledger event is written');
SELECT is((SELECT count(*)::integer FROM public.assignments
 WHERE offer_id='f8600000-0000-4000-8000-000000000001'),1,
 'only one assignment is created');

-- The open-offer partial unique index allows only one offered record per request.
-- Once the first offer is accepted, the competing artisan can receive a later
-- offer record, but the request row is already assigned and must reject acceptance.
INSERT INTO public.lead_offers(id,request_id,artisan_id)
VALUES ('f8600000-0000-4000-8000-000000000002',
 'f8500000-0000-4000-8000-000000000001',
 'f8400000-0000-4000-8000-000000000002');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub='f8100000-0000-4000-8000-000000000002';
SET LOCAL request.jwt.claim.role='authenticated';
SELECT throws_ok(
 $$SELECT public.accept_lead_offer(
   'f8600000-0000-4000-8000-000000000002',
   'f8700000-0000-4000-8000-000000000002'
 )$$,
 '55000',
 'request_not_available',
 'a competing artisan cannot accept an already-assigned request'
);
RESET ROLE;

SELECT is((SELECT count(*)::integer FROM public.assignments
 WHERE request_id='f8500000-0000-4000-8000-000000000001' AND status IN ('assigned','in_progress')),1,
 'the request has exactly one active assignment');
SELECT is((SELECT free_leads_remaining FROM public.artisans
 WHERE id='f8400000-0000-4000-8000-000000000002'),5,
 'a rejected competing acceptance does not consume free quota');
SELECT is((SELECT count(*)::integer FROM public.financial_ledger
 WHERE offer_id='f8600000-0000-4000-8000-000000000002'),0,
 'a rejected competing acceptance writes no ledger event');

SELECT * FROM finish();
ROLLBACK;
