-- P0 phase 2: use one lock order for offer lifecycle operations and one
-- authoritative expiry timestamp for both the offer row and its notification.
--
-- Lock order: lead_offers -> requests -> artisans.
-- Dispatch/expiry already lock requests before selecting an artisan. Acceptance
-- previously locked artisans before requests, allowing a lock-order inversion.

CREATE OR REPLACE FUNCTION app_private.accept_lead_offer(
  p_offer_id uuid,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_offer public.lead_offers%ROWTYPE;
  v_request public.requests%ROWTYPE;
  v_artisan public.artisans%ROWTYPE;
  v_assignment_id uuid;
  v_has_active_subscription boolean;
  v_old_status text;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_offer_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'offer_and_idempotency_key_required' USING ERRCODE = '22023';
  END IF;

  -- First lock the offer, then its request. This matches expiry/re-dispatch.
  SELECT * INTO v_offer
  FROM public.lead_offers
  WHERE id = p_offer_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'offer_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_request
  FROM public.requests
  WHERE id = v_offer.request_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_available' USING ERRCODE = '55000';
  END IF;

  -- Artisan is locked only after the request, matching create_next_offer.
  SELECT * INTO v_artisan
  FROM public.artisans
  WHERE id = v_offer.artisan_id
  FOR UPDATE;
  IF NOT FOUND OR v_artisan.user_id <> v_user_id THEN
    RAISE EXCEPTION 'offer_not_owned_by_user' USING ERRCODE = '42501';
  END IF;

  IF v_offer.status = 'accepted' THEN
    IF v_offer.acceptance_idempotency_key = p_idempotency_key THEN
      SELECT id INTO v_assignment_id
      FROM public.assignments
      WHERE offer_id = v_offer.id;
      IF v_assignment_id IS NULL THEN
        RAISE EXCEPTION 'accepted_offer_missing_assignment';
      END IF;
      RETURN v_assignment_id;
    END IF;
    RAISE EXCEPTION 'offer_already_accepted' USING ERRCODE = '23505';
  END IF;

  IF v_offer.status <> 'offered' THEN
    RAISE EXCEPTION 'offer_not_open' USING ERRCODE = '55000';
  END IF;
  IF v_offer.expires_at <= clock_timestamp() THEN
    RAISE EXCEPTION 'offer_expired' USING ERRCODE = '57014';
  END IF;
  IF v_artisan.status <> 'approved' THEN
    RAISE EXCEPTION 'artisan_not_approved' USING ERRCODE = '42501';
  END IF;
  IF v_request.status NOT IN ('offered', 'verified') THEN
    RAISE EXCEPTION 'request_not_available' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.assignments
    WHERE request_id = v_request.id
      AND status IN ('assigned', 'in_progress')
  ) THEN
    RAISE EXCEPTION 'request_already_assigned' USING ERRCODE = '23505';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.subscriptions s
    WHERE s.artisan_id = v_artisan.id
      AND s.status = 'active'
      AND s.starts_at <= clock_timestamp()
      AND s.ends_at > clock_timestamp()
  ) INTO v_has_active_subscription;

  IF v_artisan.free_leads_remaining > 0 THEN
    UPDATE public.artisans
    SET free_leads_remaining = free_leads_remaining - 1,
        updated_at = clock_timestamp()
    WHERE id = v_artisan.id;

    INSERT INTO public.financial_ledger(
      artisan_id, request_id, offer_id, event_type, amount_minor,
      currency, is_simulated, idempotency_key, metadata
    ) VALUES (
      v_artisan.id, v_request.id, v_offer.id, 'free_lead_consumed', 0,
      'MAD', true, p_idempotency_key,
      jsonb_build_object(
        'quota_before', v_artisan.free_leads_remaining,
        'quota_after', v_artisan.free_leads_remaining - 1
      )
    );
  ELSIF NOT v_has_active_subscription THEN
    INSERT INTO public.financial_ledger(
      artisan_id, request_id, offer_id, event_type, amount_minor,
      currency, is_simulated, idempotency_key, metadata
    ) VALUES (
      v_artisan.id, v_request.id, v_offer.id, 'paid_lead_simulated', 3000,
      'MAD', true, p_idempotency_key,
      jsonb_build_object('note', 'simulated only; no collection and no real debt')
    );
  END IF;

  UPDATE public.lead_offers
  SET status = 'accepted',
      responded_at = clock_timestamp(),
      accepted_at = clock_timestamp(),
      acceptance_idempotency_key = p_idempotency_key
  WHERE id = v_offer.id;

  INSERT INTO public.assignments(request_id, offer_id, artisan_id, status)
  VALUES (v_request.id, v_offer.id, v_artisan.id, 'assigned')
  RETURNING id INTO v_assignment_id;

  v_old_status := v_request.status;
  UPDATE public.requests
  SET status = 'assigned', updated_at = clock_timestamp()
  WHERE id = v_request.id;

  INSERT INTO public.request_status_history(
    request_id, old_status, new_status, changed_by, reason
  ) VALUES (
    v_request.id, v_old_status, 'assigned', v_user_id,
    'artisan accepted lead offer'
  );

  RETURN v_assignment_id;
END;
$function$;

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
  v_offered_at timestamptz;
  v_expires_at timestamptz;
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
  -- D-004: FIFO by artisan creation order; subscription status is not a sort key.
  ORDER BY a.created_at ASC, a.id ASC
  LIMIT 1
  FOR UPDATE OF a SKIP LOCKED;

  v_old_status := v_request.status;

  IF NOT FOUND THEN
    UPDATE public.requests
    SET status = 'unassigned', updated_at = clock_timestamp()
    WHERE id = p_request_id;

    INSERT INTO public.request_status_history(
      request_id, old_status, new_status, changed_by, reason
    ) VALUES (
      p_request_id, v_old_status, 'unassigned', p_changed_by,
      'no eligible artisan available for the requested service area'
    );
    RETURN NULL;
  END IF;

  v_offered_at := clock_timestamp();
  v_expires_at := v_offered_at + interval '25 minutes';

  INSERT INTO public.lead_offers(
    request_id, artisan_id, offered_at, expires_at
  ) VALUES (
    p_request_id, v_artisan.id, v_offered_at, v_expires_at
  )
  RETURNING id INTO v_offer_id;

  UPDATE public.requests
  SET status = 'offered', updated_at = clock_timestamp()
  WHERE id = p_request_id;

  INSERT INTO public.request_status_history(
    request_id, old_status, new_status, changed_by, reason
  ) VALUES (
    p_request_id, v_old_status, 'offered', p_changed_by,
    'lead offer sent to next eligible artisan in matching service area'
  );

  INSERT INTO public.notification_jobs(
    recipient_user_id, event_type, payload, idempotency_key
  ) VALUES (
    v_artisan.user_id,
    'lead_offer_created',
    jsonb_build_object(
      'offer_id', v_offer_id,
      'request_id', p_request_id,
      'expires_at', v_expires_at
    ),
    'lead-offer:' || v_offer_id::text
  )
  ON CONFLICT (idempotency_key) DO NOTHING;

  RETURN v_offer_id;
END;
$function$;
