-- Dispatch by explicit artisan service areas.
-- Legacy artisans without any service-area rows retain city-wide matching until updated.

CREATE OR REPLACE FUNCTION app_private.create_next_offer(
  p_request_id uuid,
  p_changed_by uuid DEFAULT NULL::uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.requests%ROWTYPE;
  v_artisan public.artisans%ROWTYPE;
  v_offer_id uuid;
  v_old_status text;
BEGIN
  SELECT * INTO v_request
  FROM public.requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT id INTO v_offer_id
  FROM public.lead_offers
  WHERE request_id = p_request_id
    AND status = 'offered'
    AND expires_at > clock_timestamp()
  ORDER BY offered_at DESC
  LIMIT 1;

  IF v_offer_id IS NOT NULL THEN
    RETURN v_offer_id;
  END IF;

  IF v_request.status NOT IN ('verified', 'offered', 'unassigned') THEN
    RAISE EXCEPTION 'request_not_dispatchable' USING ERRCODE = '55000';
  END IF;

  SELECT a.* INTO v_artisan
  FROM public.artisans a
  WHERE a.status = 'approved'
    AND a.trade_id = v_request.trade_id
    AND (
      EXISTS (
        SELECT 1
        FROM public.artisan_service_areas asa
        WHERE asa.artisan_id = a.id
          AND asa.city_id = v_request.city_id
          AND (
            asa.neighborhood_id IS NULL
            OR asa.neighborhood_id = v_request.neighborhood_id
          )
      )
      OR (
        NOT EXISTS (
          SELECT 1
          FROM public.artisan_service_areas legacy_asa
          WHERE legacy_asa.artisan_id = a.id
        )
        AND a.city_id = v_request.city_id
      )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.lead_offers lo
      WHERE lo.request_id = p_request_id
        AND lo.artisan_id = a.id
    )
  ORDER BY a.created_at ASC, a.id ASC
  LIMIT 1
  FOR UPDATE OF a SKIP LOCKED;

  v_old_status := v_request.status;

  IF NOT FOUND THEN
    UPDATE public.requests
    SET status = 'unassigned', updated_at = clock_timestamp()
    WHERE id = p_request_id;

    INSERT INTO public.request_status_history (
      request_id, old_status, new_status, changed_by, reason
    ) VALUES (
      p_request_id, v_old_status, 'unassigned', p_changed_by,
      'no eligible artisan available for the requested service area'
    );
    RETURN NULL;
  END IF;

  INSERT INTO public.lead_offers (
    request_id, artisan_id, offered_at, expires_at
  ) VALUES (
    p_request_id, v_artisan.id, clock_timestamp(),
    clock_timestamp() + interval '25 minutes'
  )
  RETURNING id INTO v_offer_id;

  UPDATE public.requests
  SET status = 'offered', updated_at = clock_timestamp()
  WHERE id = p_request_id;

  INSERT INTO public.request_status_history (
    request_id, old_status, new_status, changed_by, reason
  ) VALUES (
    p_request_id, v_old_status, 'offered', p_changed_by,
    'lead offer sent to next eligible artisan in matching service area'
  );

  INSERT INTO public.notification_jobs (
    recipient_user_id, event_type, payload, idempotency_key
  ) VALUES (
    v_artisan.user_id,
    'lead_offer_created',
    jsonb_build_object(
      'offer_id', v_offer_id,
      'request_id', p_request_id,
      'expires_at', clock_timestamp() + interval '25 minutes'
    ),
    'lead-offer:' || v_offer_id::text
  )
  ON CONFLICT (idempotency_key) DO NOTHING;

  RETURN v_offer_id;
END;
$function$;
