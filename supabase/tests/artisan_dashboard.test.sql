-- Run with: supabase test db
-- Exercises the artisan dashboard read API and its connected lifecycle using
-- synthetic rows only. The entire test is rolled back; no Auth user or business
-- data persists.
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(12);

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('d9100000-0000-4000-8000-000000000001','authenticated','authenticated',
 'artisan-dashboard-test@example.invalid','',now(),'{}'::jsonb,
 '{"full_name":"Artisan Dashboard Test"}'::jsonb,now(),now());

INSERT INTO public.trades(id,slug,name_ar)
VALUES ('d9200000-0000-4000-8000-000000000001','dashboard-test-trade','اختبار لوحة الحرفي');
INSERT INTO public.cities(id,slug,name_ar)
VALUES ('d9300000-0000-4000-8000-000000000001','dashboard-test-city','اختبار لوحة الحرفي');
INSERT INTO public.artisans(id,user_id,trade_id,city_id,display_name,status,verification_level,free_leads_remaining)
VALUES ('d9400000-0000-4000-8000-000000000001',
 'd9100000-0000-4000-8000-000000000001',
 'd9200000-0000-4000-8000-000000000001',
 'd9300000-0000-4000-8000-000000000001',
 'Synthetic Dashboard Artisan','approved','basic',5);
INSERT INTO public.requests(id,customer_name,customer_phone_e164,trade_id,city_id,description,status)
VALUES ('d9500000-0000-4000-8000-000000000001','Synthetic Dashboard Customer','+19999999999',
 'd9200000-0000-4000-8000-000000000001',
 'd9300000-0000-4000-8000-000000000001',
 'Synthetic request for dashboard integration test only.','offered');
INSERT INTO public.lead_offers(id,request_id,artisan_id,offered_at,expires_at)
VALUES ('d9600000-0000-4000-8000-000000000001',
 'd9500000-0000-4000-8000-000000000001',
 'd9400000-0000-4000-8000-000000000001',now(),now()+interval '25 minutes');

CREATE TEMP TABLE dashboard_test_results(
  stage text PRIMARY KEY,
  payload jsonb,
  assignment_id uuid
);
GRANT INSERT,SELECT ON dashboard_test_results TO authenticated;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub='d9100000-0000-4000-8000-000000000001';
SET LOCAL request.jwt.claim.role='authenticated';

INSERT INTO dashboard_test_results(stage,payload)
SELECT 'before_accept',public.get_my_artisan_dashboard();

INSERT INTO dashboard_test_results(stage,assignment_id)
SELECT 'accepted',public.accept_lead_offer(
 'd9600000-0000-4000-8000-000000000001',
 'd9700000-0000-4000-8000-000000000001'
);
INSERT INTO dashboard_test_results(stage,assignment_id)
SELECT 'accepted_retry',public.accept_lead_offer(
 'd9600000-0000-4000-8000-000000000001',
 'd9700000-0000-4000-8000-000000000001'
);

INSERT INTO dashboard_test_results(stage,payload)
SELECT 'after_accept',public.get_my_artisan_dashboard();

SELECT public.update_assignment_status(
 (SELECT assignment_id FROM dashboard_test_results WHERE stage='accepted'),
 'in_progress'
);
SELECT public.update_assignment_status(
 (SELECT assignment_id FROM dashboard_test_results WHERE stage='accepted'),
 'completed'
);

INSERT INTO dashboard_test_results(stage,payload)
SELECT 'completed',public.get_my_artisan_dashboard();
RESET ROLE;

SELECT is((SELECT (payload #>> '{stats,pending_offers}')::integer
 FROM dashboard_test_results WHERE stage='before_accept'),1,
 'dashboard reports one pending offer');
SELECT is((SELECT jsonb_array_length(payload->'offers')
 FROM dashboard_test_results WHERE stage='before_accept'),1,
 'dashboard returns the pending offer card');
SELECT ok(NOT ((SELECT payload->'offers'->0 FROM dashboard_test_results
 WHERE stage='before_accept') ? 'customer_phone_e164'),
 'customer phone is not exposed before offer acceptance');
SELECT is((SELECT count(DISTINCT assignment_id)::integer
 FROM dashboard_test_results WHERE stage IN ('accepted','accepted_retry')),1,
 'idempotent retry returns the same assignment');
SELECT is((SELECT jsonb_array_length(payload->'assignments')
 FROM dashboard_test_results WHERE stage='after_accept'),1,
 'accepted assignment appears on the dashboard');
SELECT is((SELECT payload->'assignments'->0->>'customer_phone_e164'
 FROM dashboard_test_results WHERE stage='after_accept'),'+19999999999',
 'customer contact is visible after assignment to its artisan');
SELECT is((SELECT (payload #>> '{stats,completed_assignments}')::integer
 FROM dashboard_test_results WHERE stage='completed'),1,
 'completed assignment is reflected in dashboard stats');
SELECT is((SELECT free_leads_remaining FROM public.artisans
 WHERE id='d9400000-0000-4000-8000-000000000001'),4,
 'free quota is consumed exactly once');
SELECT is((SELECT count(*)::integer FROM public.financial_ledger
 WHERE offer_id='d9600000-0000-4000-8000-000000000001'),1,
 'exactly one ledger event is written');
SELECT ok(NOT has_function_privilege('anon','public.get_my_artisan_dashboard()','EXECUTE'),
 'anon cannot execute the dashboard API');
SELECT ok(has_function_privilege('authenticated','public.get_my_artisan_dashboard()','EXECUTE'),
 'authenticated can execute the dashboard API');
SELECT ok(NOT (SELECT prosecdef FROM pg_proc
 WHERE oid='public.get_my_artisan_dashboard()'::regprocedure),
 'public dashboard wrapper is SECURITY INVOKER');
SELECT * FROM finish();
ROLLBACK;
