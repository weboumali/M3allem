CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
BEGIN;
SELECT plan(9);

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

SELECT * FROM finish();
ROLLBACK;
