-- Let an authenticated artisan replace their service-area selection atomically.
CREATE OR REPLACE FUNCTION public.update_my_artisan_service_areas(
  p_neighborhood_ids uuid[]
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_artisan public.artisans%ROWTYPE;
  v_neighborhood_count integer;
  v_saved_count integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE = '42501';
  END IF;

  SELECT a.* INTO v_artisan
  FROM public.artisans a
  WHERE a.user_id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ARTISAN_PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_artisan.status NOT IN ('pending', 'approved') THEN
    RAISE EXCEPTION 'ARTISAN_PROFILE_NOT_EDITABLE' USING ERRCODE = '55000';
  END IF;

  IF p_neighborhood_ids IS NULL
     OR cardinality(p_neighborhood_ids) < 1
     OR cardinality(p_neighborhood_ids) > 20 THEN
    RAISE EXCEPTION 'SELECT_BETWEEN_1_AND_20_SERVICE_AREAS' USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT n.id)::integer
  INTO v_neighborhood_count
  FROM public.neighborhoods n
  WHERE n.id = ANY(p_neighborhood_ids)
    AND n.city_id = v_artisan.city_id
    AND n.is_active;

  IF v_neighborhood_count <> cardinality(p_neighborhood_ids) THEN
    RAISE EXCEPTION 'INVALID_OR_DUPLICATE_SERVICE_AREAS' USING ERRCODE = '22023';
  END IF;

  DELETE FROM public.artisan_service_areas
  WHERE artisan_id = v_artisan.id;

  INSERT INTO public.artisan_service_areas (
    artisan_id, city_id, neighborhood_id
  )
  SELECT v_artisan.id, v_artisan.city_id, n.id
  FROM public.neighborhoods n
  WHERE n.id = ANY(p_neighborhood_ids)
    AND n.city_id = v_artisan.city_id
    AND n.is_active;

  GET DIAGNOSTICS v_saved_count = ROW_COUNT;
  RETURN v_saved_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.update_my_artisan_service_areas(uuid[])
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_my_artisan_service_areas(uuid[])
  TO authenticated;
