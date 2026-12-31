-- Allow artisans to select multiple active neighborhoods in their base city.
-- The artisan row and all service-area rows are created atomically.

DROP POLICY IF EXISTS artisan_areas_insert_own ON public.artisan_service_areas;

CREATE POLICY artisan_areas_insert_own ON public.artisan_service_areas
  FOR INSERT TO authenticated WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.artisans a
      WHERE a.id = artisan_service_areas.artisan_id
        AND a.user_id = (SELECT auth.uid())
        AND a.status = 'pending'
    )
    AND EXISTS (
      SELECT 1
      FROM public.cities c
      WHERE c.id = artisan_service_areas.city_id
        AND c.is_active
    )
    AND (
      artisan_service_areas.neighborhood_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.neighborhoods n
        WHERE n.id = artisan_service_areas.neighborhood_id
          AND n.city_id = artisan_service_areas.city_id
          AND n.is_active
      )
    )
  );

CREATE OR REPLACE FUNCTION public.register_artisan_with_service_areas(
  p_trade_id uuid,
  p_city_id uuid,
  p_neighborhood_ids uuid[],
  p_display_name text,
  p_bio text DEFAULT NULL,
  p_experience_years smallint DEFAULT 0
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_artisan_id uuid;
  v_neighborhood_count integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF p_neighborhood_ids IS NULL
     OR cardinality(p_neighborhood_ids) < 1
     OR cardinality(p_neighborhood_ids) > 20 THEN
    RAISE EXCEPTION 'SELECT_BETWEEN_1_AND_20_SERVICE_AREAS' USING ERRCODE = '22023';
  END IF;

  IF p_display_name IS NULL
     OR length(btrim(p_display_name)) < 2
     OR length(btrim(p_display_name)) > 120 THEN
    RAISE EXCEPTION 'INVALID_DISPLAY_NAME' USING ERRCODE = '22023';
  END IF;

  IF p_experience_years IS NULL OR p_experience_years < 0 OR p_experience_years > 50 THEN
    RAISE EXCEPTION 'INVALID_EXPERIENCE_YEARS' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.trades t
    WHERE t.id = p_trade_id AND t.is_active
  ) THEN
    RAISE EXCEPTION 'TRADE_NOT_AVAILABLE' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.cities c
    WHERE c.id = p_city_id AND c.is_active
  ) THEN
    RAISE EXCEPTION 'CITY_NOT_AVAILABLE' USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT n.id)::integer
  INTO v_neighborhood_count
  FROM public.neighborhoods n
  WHERE n.id = ANY(p_neighborhood_ids)
    AND n.city_id = p_city_id
    AND n.is_active;

  IF v_neighborhood_count <> cardinality(p_neighborhood_ids) THEN
    RAISE EXCEPTION 'INVALID_OR_DUPLICATE_SERVICE_AREAS' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.artisans (
    user_id, trade_id, city_id, display_name, bio, experience_years
  ) VALUES (
    v_user_id, p_trade_id, p_city_id, btrim(p_display_name),
    NULLIF(btrim(coalesce(p_bio, '')), ''), p_experience_years
  )
  RETURNING id INTO v_artisan_id;

  INSERT INTO public.artisan_service_areas (
    artisan_id, city_id, neighborhood_id
  )
  SELECT v_artisan_id, p_city_id, n.id
  FROM public.neighborhoods n
  WHERE n.id = ANY(p_neighborhood_ids)
    AND n.city_id = p_city_id
    AND n.is_active;

  RETURN v_artisan_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) TO authenticated;
