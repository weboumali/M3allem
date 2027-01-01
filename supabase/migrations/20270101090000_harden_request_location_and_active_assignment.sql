-- P0 hardening: enforce request location ownership and one active assignment per request.
-- The previous RLS predicate used an unqualified city_id inside the neighborhoods
-- subquery; PostgreSQL resolved it to n.city_id, making the comparison tautological.
DROP POLICY IF EXISTS requests_insert_anon ON public.requests;
CREATE POLICY requests_insert_anon ON public.requests
  FOR INSERT TO anon
  WITH CHECK (
    customer_user_id IS NULL
    AND status = 'pending'
    AND EXISTS (
      SELECT 1 FROM public.trades t
      WHERE t.id = requests.trade_id AND t.is_active
    )
    AND EXISTS (
      SELECT 1 FROM public.cities c
      WHERE c.id = requests.city_id AND c.is_active
    )
    AND (
      requests.neighborhood_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.neighborhoods n
        WHERE n.id = requests.neighborhood_id
          AND n.city_id = requests.city_id
          AND n.is_active
      )
    )
  );

DROP POLICY IF EXISTS requests_insert_authenticated ON public.requests;
CREATE POLICY requests_insert_authenticated ON public.requests
  FOR INSERT TO authenticated
  WITH CHECK (
    customer_user_id = (SELECT auth.uid())
    AND status = 'pending'
    AND EXISTS (
      SELECT 1 FROM public.trades t
      WHERE t.id = requests.trade_id AND t.is_active
    )
    AND EXISTS (
      SELECT 1 FROM public.cities c
      WHERE c.id = requests.city_id AND c.is_active
    )
    AND (
      requests.neighborhood_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.neighborhoods n
        WHERE n.id = requests.neighborhood_id
          AND n.city_id = requests.city_id
          AND n.is_active
      )
    )
  );

-- Keep the RPC's row-locking protocol as the primary concurrency control and
-- add a database invariant as a final guard against duplicate active assignments.
CREATE UNIQUE INDEX IF NOT EXISTS assignments_one_active_per_request_idx
  ON public.assignments(request_id)
  WHERE status IN ('assigned', 'in_progress');
