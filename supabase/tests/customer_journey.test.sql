CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(11);

SELECT ok(NOT has_table_privilege('anon','public.requests','INSERT'),
  'anonymous clients cannot bypass the customer request RPC');
SELECT ok(NOT has_table_privilege('authenticated','public.requests','INSERT'),
  'authenticated clients cannot bypass the customer request RPC');
SELECT ok(has_function_privilege('anon',
  'public.create_customer_request(text,text,uuid,uuid,uuid,text,text)','EXECUTE'),
  'guests can create a request through the validated RPC');
SELECT ok(has_function_privilege('authenticated',
  'public.create_customer_request(text,text,uuid,uuid,uuid,text,text)','EXECUTE'),
  'authenticated customers can create a request through the validated RPC');
SELECT ok(has_function_privilege('anon','public.track_customer_request(text)','EXECUTE'),
  'guests can track a request with its secret token');
SELECT ok(has_function_privilege('authenticated','public.track_customer_request(text)','EXECUTE'),
  'authenticated customers can track a request with its secret token');
SELECT ok((SELECT prosecdef FROM pg_proc
  WHERE oid='public.create_customer_request(text,text,uuid,uuid,uuid,text,text)'::regprocedure),
  'request creation RPC is SECURITY DEFINER');
SELECT ok((SELECT prosecdef FROM pg_proc
  WHERE oid='public.track_customer_request(text)'::regprocedure),
  'tracking RPC is SECURITY DEFINER');
SELECT ok(EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
  AND indexname='requests_customer_tracking_token_hash_uidx'),
  'tracking token digests are unique');
SELECT ok(has_table_privilege('anon','public.requests','SELECT'),
  'anon may reach the table privilege layer but row visibility is governed by RLS');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_policy
  WHERE polrelid='public.requests'::regclass
    AND polcmd IN ('r','*')
    AND ('anon'::regrole::oid = ANY (polroles) OR 'public'::regrole::oid = ANY (polroles))
  ),
  'anonymous role has no SELECT policy and cannot read request rows directly');

SELECT * FROM finish();
ROLLBACK;
