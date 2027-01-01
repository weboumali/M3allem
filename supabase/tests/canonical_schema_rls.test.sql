-- Run with: supabase test db
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(14);
SELECT ok(
  (SELECT count(*) = 17 AND bool_and(c.relrowsecurity)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND c.relkind='r'),
  'all 17 application tables have RLS enabled'
);
SELECT ok(NOT has_function_privilege('anon','public.accept_lead_offer(uuid,uuid)','EXECUTE'),
  'anon cannot execute the acceptance RPC');
SELECT ok(has_function_privilege('authenticated','public.accept_lead_offer(uuid,uuid)','EXECUTE'),
  'authenticated can execute the acceptance RPC');
SELECT ok(NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.accept_lead_offer(uuid,uuid)'::regprocedure),
  'public RPC wrapper is SECURITY INVOKER');
SELECT ok(NOT has_table_privilege('anon','public.profiles','SELECT'),
  'anon cannot read profiles');
SELECT ok(NOT has_table_privilege('authenticated','public.artisans','UPDATE'),
  'artisan clients cannot update protected artisan fields');
SELECT ok(NOT has_table_privilege('anon','public.requests','INSERT'),
  'guest clients cannot bypass the validated request creation RPC');
SELECT ok(NOT has_table_privilege('authenticated','public.requests','INSERT'),
  'authenticated clients cannot bypass the validated request creation RPC');
SELECT ok(EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
  AND indexname='artisan_service_areas_city_neighborhood_idx'),
  'artisan service area composite location FK is indexed');
SELECT ok(EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
  AND indexname='requests_city_neighborhood_idx'),
  'request composite location FK is indexed');
SELECT ok(EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
  AND indexname='assignments_one_active_per_request_idx'),
  'database prevents more than one active assignment per request');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_policy
  WHERE polrelid='public.requests'::regclass AND polname='requests_insert_anon'),
  'guest inserts are available only through the validated RPC');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_policy
  WHERE polrelid='public.requests'::regclass AND polname='requests_insert_authenticated'),
  'authenticated inserts are available only through the validated RPC');
SELECT is((SELECT count(*)::integer FROM public.trades WHERE is_active), 6,
  'six initial active trades are seeded');
SELECT * FROM finish();
ROLLBACK;
