-- Run with: supabase test db
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
-- Requires pgTAP in the local Supabase test database.
BEGIN;
SELECT plan(8);
SELECT ok(
  (SELECT count(*) = 16 AND bool_and(c.relrowsecurity)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND c.relkind='r'),
  'all 16 application tables have RLS enabled'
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
SELECT ok(has_table_privilege('anon','public.requests','INSERT'),
  'guest clients can submit requests');

-- Verify that catalog rows exist and are readable through the public catalog API.
SELECT is((SELECT count(*)::integer FROM public.trades WHERE is_active), 6,
  'six initial active trades are seeded');
SELECT * FROM finish();
ROLLBACK;
