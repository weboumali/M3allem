-- P1-C: private allow-list for the first platform administrator.
-- No public client role can read or mutate this table.
CREATE TABLE IF NOT EXISTS app_private.admin_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text NOT NULL UNIQUE,
  role text NOT NULL DEFAULT 'admin' CHECK (role IN ('admin')),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  created_by text NOT NULL DEFAULT 'project_owner'
);

REVOKE ALL ON TABLE app_private.admin_memberships FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE app_private.admin_memberships TO service_role;

INSERT INTO app_private.admin_memberships(email, role, is_active)
VALUES ('weboumali@gmail.com', 'admin', true)
ON CONFLICT (email) DO UPDATE
SET role = EXCLUDED.role, is_active = EXCLUDED.is_active;

COMMENT ON TABLE app_private.admin_memberships IS
'Private administrator allow-list. Membership is checked server-side against a verified Supabase Auth identity; never expose through PostgREST.';


-- The Edge Function checks membership through the caller's JWT context.
-- The function reveals only a boolean and never exposes membership rows.
CREATE OR REPLACE FUNCTION public.is_current_user_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    (auth.jwt() ->> 'email_verified') = 'true'
    AND EXISTS (
      SELECT 1
      FROM app_private.admin_memberships m
      WHERE lower(m.email) = lower(auth.jwt() ->> 'email')
        AND m.is_active = true
        AND m.role = 'admin'
    ),
    false
  );
$$;

REVOKE ALL ON FUNCTION public.is_current_user_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_current_user_admin() TO authenticated;
