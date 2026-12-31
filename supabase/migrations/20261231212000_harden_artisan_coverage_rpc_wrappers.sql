-- Keep SECURITY DEFINER implementations outside the exposed public API schema.
-- Public RPC entry points are SECURITY INVOKER wrappers, matching the existing
-- app_private RPC pattern used by the platform's transactional functions.

ALTER FUNCTION public.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) SET SCHEMA app_private;

ALTER FUNCTION public.update_my_artisan_service_areas(uuid[])
  SET SCHEMA app_private;

GRANT USAGE ON SCHEMA app_private TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.update_my_artisan_service_areas(uuid[])
  TO authenticated;

CREATE OR REPLACE FUNCTION public.register_artisan_with_service_areas(
  p_trade_id uuid,
  p_city_id uuid,
  p_neighborhood_ids uuid[],
  p_display_name text,
  p_bio text DEFAULT NULL,
  p_experience_years smallint DEFAULT 0
)
RETURNS uuid
LANGUAGE sql
SET search_path = ''
AS $function$
  SELECT app_private.register_artisan_with_service_areas(
    p_trade_id, p_city_id, p_neighborhood_ids,
    p_display_name, p_bio, p_experience_years
  );
$function$;

CREATE OR REPLACE FUNCTION public.update_my_artisan_service_areas(
  p_neighborhood_ids uuid[]
)
RETURNS integer
LANGUAGE sql
SET search_path = ''
AS $function$
  SELECT app_private.update_my_artisan_service_areas(p_neighborhood_ids);
$function$;

REVOKE ALL ON FUNCTION public.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.register_artisan_with_service_areas(
  uuid, uuid, uuid[], text, text, smallint
) TO authenticated;

REVOKE ALL ON FUNCTION public.update_my_artisan_service_areas(uuid[])
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_my_artisan_service_areas(uuid[])
  TO authenticated;
