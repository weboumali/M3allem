CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(16);

SELECT ok(to_regclass('app_private.admin_memberships') IS NOT NULL,
  'private admin membership allow-list exists');
SELECT ok(NOT has_table_privilege('anon','app_private.admin_memberships','SELECT'),
  'anonymous users cannot read admin memberships');
SELECT ok(NOT has_table_privilege('authenticated','app_private.admin_memberships','SELECT'),
  'authenticated users cannot read admin memberships');
SELECT ok(NOT has_table_privilege('anon','app_private.admin_memberships','INSERT'),
  'anonymous users cannot create admin memberships');
SELECT ok(NOT has_table_privilege('authenticated','app_private.admin_memberships','INSERT'),
  'authenticated users cannot grant themselves admin membership');
SELECT ok(has_function_privilege('authenticated','public.is_current_user_admin()','EXECUTE'),
  'authenticated sessions can ask the server for their admin boolean');
SELECT ok(NOT has_function_privilege('anon','public.is_current_user_admin()','EXECUTE'),
  'anonymous sessions cannot invoke the admin membership check');
SELECT ok((SELECT prosecdef FROM pg_proc
  WHERE oid='public.is_current_user_admin()'::regprocedure),
  'admin membership check runs with controlled definer privileges');
SELECT ok(EXISTS (SELECT 1 FROM app_private.admin_memberships
  WHERE lower(email)='weboumali@gmail.com' AND role='admin' AND is_active),
  'the nominated initial administrator is provisioned in the migration');

SELECT ok((SELECT relrowsecurity FROM pg_class
  WHERE oid='app_private.admin_memberships'::regclass),
  'RLS is enabled on the private administrator allow-list');
SELECT ok(position('email_confirmed_at' in pg_get_functiondef('public.is_current_user_admin()'::regprocedure)) > 0,
  'admin authorization checks Auth email confirmation in the database');
SELECT ok(position('email_verified' in pg_get_functiondef('public.is_current_user_admin()'::regprocedure)) = 0,
  'admin authorization does not depend on a non-standard JWT email_verified claim');

-- Synthetic Auth identities are confined to this rolled-back local pgTAP transaction.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
  ('00000000-0000-4000-8000-000000000001','authenticated','authenticated',
   'weboumali@gmail.com','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000000002','authenticated','authenticated',
   'ordinary-admin-test@example.invalid','',now(),'{}','{}',now(),now());

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
SELECT ok(public.is_current_user_admin(),
  'confirmed Auth identity with active allow-list membership is admin');

UPDATE auth.users SET email_confirmed_at=NULL
WHERE id='00000000-0000-4000-8000-000000000001';
SELECT ok(NOT public.is_current_user_admin(),
  'unconfirmed Auth email cannot pass admin authorization');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
SELECT ok(NOT public.is_current_user_admin(),
  'confirmed ordinary user without allow-list membership is not admin');

UPDATE app_private.admin_memberships SET is_active=false
WHERE lower(email)='weboumali@gmail.com';
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
SELECT ok(NOT public.is_current_user_admin(),
  'disabled admin membership is denied');

SELECT * FROM finish();
ROLLBACK;
