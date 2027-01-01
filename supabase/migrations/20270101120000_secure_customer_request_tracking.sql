-- P1-B: secure guest/customer request creation and privacy-preserving tracking.
-- The raw tracking token is held only by the customer; the database stores its SHA-256 digest.
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

ALTER TABLE public.requests
  ADD COLUMN customer_tracking_token_hash bytea;

CREATE UNIQUE INDEX requests_customer_tracking_token_hash_uidx
  ON public.requests(customer_tracking_token_hash)
  WHERE customer_tracking_token_hash IS NOT NULL;

-- All customer writes must go through the validated RPC so every request has a tracking secret.
DROP POLICY IF EXISTS requests_insert_anon ON public.requests;
DROP POLICY IF EXISTS requests_insert_authenticated ON public.requests;
REVOKE INSERT ON public.requests FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_customer_request(
  p_customer_name text,
  p_customer_phone_e164 text,
  p_trade_id uuid,
  p_city_id uuid,
  p_neighborhood_id uuid,
  p_description text,
  p_tracking_token text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_customer_user_id uuid;
  v_token_hash bytea;
  v_request_id uuid;
BEGIN
  IF p_customer_name IS NULL OR length(btrim(p_customer_name)) NOT BETWEEN 2 AND 120
     OR p_customer_phone_e164 IS NULL OR p_customer_phone_e164 !~ '^\+[1-9][0-9]{7,14}$'
     OR p_description IS NULL OR length(btrim(p_description)) NOT BETWEEN 10 AND 3000
     OR p_tracking_token IS NULL OR p_tracking_token !~ '^[a-f0-9]{64}$'
     OR p_trade_id IS NULL OR p_city_id IS NULL OR p_neighborhood_id IS NULL THEN
    RAISE EXCEPTION 'invalid_customer_request' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.trades t WHERE t.id=p_trade_id AND t.is_active)
     OR NOT EXISTS (SELECT 1 FROM public.cities c WHERE c.id=p_city_id AND c.is_active)
     OR NOT EXISTS (
       SELECT 1 FROM public.neighborhoods n
       WHERE n.id=p_neighborhood_id AND n.city_id=p_city_id AND n.is_active
     ) THEN
    RAISE EXCEPTION 'invalid_or_inactive_catalog_selection' USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_customer_user_id
  FROM public.profiles p WHERE p.id=v_user_id;

  v_token_hash := extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256');
  SELECT r.id INTO v_request_id
  FROM public.requests r
  WHERE r.customer_tracking_token_hash=v_token_hash;

  IF v_request_id IS NOT NULL THEN
    RETURN v_request_id;
  END IF;

  INSERT INTO public.requests(
    customer_user_id, customer_name, customer_phone_e164,
    trade_id, city_id, neighborhood_id, description, status,
    customer_tracking_token_hash
  ) VALUES (
    v_customer_user_id, btrim(p_customer_name), p_customer_phone_e164,
    p_trade_id, p_city_id, p_neighborhood_id, btrim(p_description), 'pending',
    v_token_hash
  )
  ON CONFLICT (customer_tracking_token_hash)
    WHERE customer_tracking_token_hash IS NOT NULL
  DO NOTHING
  RETURNING id INTO v_request_id;

  IF v_request_id IS NULL THEN
    SELECT r.id INTO v_request_id FROM public.requests r
    WHERE r.customer_tracking_token_hash=v_token_hash;
  END IF;
  RETURN v_request_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.track_customer_request(p_tracking_token text)
RETURNS TABLE(
  request_reference text,
  service_name text,
  city_name text,
  neighborhood_name text,
  public_status text,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    'M3-' || upper(substr(r.id::text,1,8)),
    t.name_ar,
    c.name_ar,
    n.name_ar,
    CASE
      WHEN r.status IN ('assigned','in_progress','completed') THEN 'assigned'
      WHEN r.status IN ('verified','offered') THEN 'verifying'
      ELSE 'received'
    END,
    r.created_at
  FROM public.requests r
  JOIN public.trades t ON t.id=r.trade_id
  JOIN public.cities c ON c.id=r.city_id
  LEFT JOIN public.neighborhoods n ON n.id=r.neighborhood_id
  WHERE p_tracking_token ~ '^[a-f0-9]{64}$'
    AND r.customer_tracking_token_hash=extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256')
  LIMIT 1;
$function$;

REVOKE ALL ON FUNCTION public.create_customer_request(text,text,uuid,uuid,uuid,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_customer_request(text,text,uuid,uuid,uuid,text,text)
  TO anon, authenticated;
REVOKE ALL ON FUNCTION public.track_customer_request(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.track_customer_request(text)
  TO anon, authenticated;
