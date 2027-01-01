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
