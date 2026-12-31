CREATE POLICY admin_actions_deny_client ON public.admin_actions
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
CREATE POLICY notification_jobs_deny_client ON public.notification_jobs
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
