-- P1-C hardening: enforce defense-in-depth on the private allow-list and
-- derive email confirmation from the Auth user row, not a non-standard JWT claim.
ALTER TABLE app_private.admin_memberships ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE app_private.admin_memberships FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE app_private.admin_memberships TO service_role;

CREATE OR REPLACE FUNCTION public.is_current_user_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    EXISTS (
      SELECT 1
      FROM auth.users u
      JOIN app_private.admin_memberships m
        ON lower(m.email) = lower(u.email)
      WHERE u.id = auth.uid()
        AND u.email_confirmed_at IS NOT NULL
        AND m.is_active = true
        AND m.role = 'admin'
    ),
    false
  );
$$;

REVOKE ALL ON FUNCTION public.is_current_user_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_current_user_admin() TO authenticated;
