-- P2-A: durable notification leases, retries, fencing and terminal failures.
ALTER TABLE public.notification_jobs
  ADD COLUMN lease_token uuid,
  ADD COLUMN lease_expires_at timestamptz,
  ADD COLUMN max_attempts smallint NOT NULL DEFAULT 5,
  ADD COLUMN last_error_code text,
  ADD COLUMN sent_at timestamptz,
  ADD COLUMN provider_message_id text;

ALTER TABLE public.notification_jobs
  ADD CONSTRAINT notification_jobs_max_attempts_check CHECK (max_attempts BETWEEN 1 AND 10),
  ADD CONSTRAINT notification_jobs_attempts_max_check CHECK (attempts <= max_attempts),
  ADD CONSTRAINT notification_jobs_lease_check CHECK (
    (status = 'processing' AND lease_token IS NOT NULL AND lease_expires_at IS NOT NULL)
    OR (status <> 'processing' AND lease_token IS NULL AND lease_expires_at IS NULL)
  ),
  ADD CONSTRAINT notification_jobs_error_code_check
    CHECK (last_error_code IS NULL OR last_error_code ~ '^[a-z0-9_]{1,64}$');

CREATE INDEX notification_jobs_lease_expiry_idx
  ON public.notification_jobs (lease_expires_at) WHERE status = 'processing';
CREATE INDEX notification_jobs_pending_claim_idx
  ON public.notification_jobs (available_at, created_at) WHERE status = 'pending';

CREATE OR REPLACE FUNCTION app_private.claim_notification_jobs(p_limit integer DEFAULT 10, p_lease_seconds integer DEFAULT 90)
RETURNS TABLE (
  job_id uuid, lease_token uuid, event_type text, payload jsonb,
  recipient_phone_e164 text, artisan_display_name text, trade_name_ar text,
  city_name_ar text, neighborhood_name_ar text, request_reference text,
  offer_is_actionable boolean
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 50 THEN
    RAISE EXCEPTION 'invalid_batch_size' USING ERRCODE = '22023';
  END IF;
  IF p_lease_seconds IS NULL OR p_lease_seconds NOT BETWEEN 30 AND 600 THEN
    RAISE EXCEPTION 'invalid_lease_duration' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  WITH exhausted AS (
    UPDATE public.notification_jobs j
    SET status='failed', processed_at=pg_catalog.clock_timestamp(),
        last_error_code='max_attempts_exceeded', lease_token=NULL, lease_expires_at=NULL
    WHERE j.attempts >= j.max_attempts
      AND (j.status IN ('pending','failed')
        OR (j.status='processing' AND j.lease_expires_at <= pg_catalog.clock_timestamp()))
    RETURNING j.id
  ),
  candidates AS (
    SELECT j.id FROM public.notification_jobs j
    WHERE j.attempts < j.max_attempts
      AND ((j.status='pending' AND j.available_at <= pg_catalog.clock_timestamp())
        OR (j.status='processing' AND j.lease_expires_at <= pg_catalog.clock_timestamp()))
    ORDER BY j.available_at, j.created_at, j.id
    FOR UPDATE SKIP LOCKED LIMIT p_limit
  ),
  claimed AS (
    UPDATE public.notification_jobs j
    SET status='processing', attempts=j.attempts+1,
        lease_token=pg_catalog.gen_random_uuid(),
        lease_expires_at=pg_catalog.clock_timestamp()+pg_catalog.make_interval(secs=>p_lease_seconds),
        processed_at=NULL, last_error_code=NULL
    FROM candidates c WHERE j.id=c.id
    RETURNING j.id,j.lease_token,j.event_type,j.payload,j.recipient_user_id,j.recipient_phone_e164
  )
  SELECT c.id,c.lease_token,c.event_type,c.payload,
    COALESCE(NULLIF(pg_catalog.btrim(c.recipient_phone_e164),''),NULLIF(pg_catalog.btrim(p.phone_e164),'')),
    a.display_name,tr.name_ar,ci.name_ar,n.name_ar,
    CASE WHEN lo.request_id IS NOT NULL
      THEN pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(lo.request_id::text,'-',''),1,8))
      ELSE NULL END,
    COALESCE(lo.status='offered' AND lo.expires_at>pg_catalog.clock_timestamp(),false)
  FROM claimed c
  LEFT JOIN public.lead_offers lo
    ON lo.id=CASE WHEN c.payload->>'offer_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      THEN (c.payload->>'offer_id')::uuid ELSE NULL END
  LEFT JOIN public.artisans a ON a.id=lo.artisan_id
  LEFT JOIN public.profiles p ON p.id=COALESCE(c.recipient_user_id,a.user_id)
  LEFT JOIN public.requests r ON r.id=lo.request_id
  LEFT JOIN public.trades tr ON tr.id=r.trade_id
  LEFT JOIN public.cities ci ON ci.id=r.city_id
  LEFT JOIN public.neighborhoods n ON n.id=r.neighborhood_id
  ORDER BY c.id;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.complete_notification_job(
  p_job_id uuid,p_lease_token uuid,p_provider_message_id text DEFAULT NULL
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_rows integer;
BEGIN
  IF p_provider_message_id IS NOT NULL AND pg_catalog.length(p_provider_message_id)>200 THEN
    RAISE EXCEPTION 'invalid_provider_message_id' USING ERRCODE='22023';
  END IF;
  UPDATE public.notification_jobs SET status='sent',sent_at=pg_catalog.clock_timestamp(),
    processed_at=pg_catalog.clock_timestamp(),provider_message_id=p_provider_message_id,
    lease_token=NULL,lease_expires_at=NULL,last_error_code=NULL
  WHERE id=p_job_id AND status='processing' AND lease_token=p_lease_token;
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  RETURN v_rows=1;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.fail_notification_job(
  p_job_id uuid,p_lease_token uuid,p_error_code text,p_retryable boolean DEFAULT true
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_status text;
BEGIN
  IF p_error_code IS NULL OR p_error_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION 'invalid_error_code' USING ERRCODE='22023';
  END IF;
  UPDATE public.notification_jobs j SET
    status=CASE WHEN p_retryable AND j.attempts<j.max_attempts THEN 'pending' ELSE 'failed' END,
    available_at=CASE WHEN p_retryable AND j.attempts<j.max_attempts
      THEN pg_catalog.clock_timestamp()+pg_catalog.make_interval(secs=>
        LEAST(3600,15*pg_catalog.power(2,LEAST(GREATEST(j.attempts-1,0),8))::integer))
      ELSE j.available_at END,
    processed_at=CASE WHEN p_retryable AND j.attempts<j.max_attempts THEN NULL ELSE pg_catalog.clock_timestamp() END,
    last_error_code=p_error_code,lease_token=NULL,lease_expires_at=NULL
  WHERE j.id=p_job_id AND j.status='processing' AND j.lease_token=p_lease_token
  RETURNING status INTO v_status;
  RETURN v_status;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.cancel_notification_job(
  p_job_id uuid,p_lease_token uuid,p_reason_code text DEFAULT 'not_actionable'
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_rows integer;
BEGIN
  IF p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION 'invalid_reason_code' USING ERRCODE='22023';
  END IF;
  UPDATE public.notification_jobs SET status='cancelled',processed_at=pg_catalog.clock_timestamp(),
    last_error_code=p_reason_code,lease_token=NULL,lease_expires_at=NULL
  WHERE id=p_job_id AND status='processing' AND lease_token=p_lease_token;
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  RETURN v_rows=1;
END;
$function$;

CREATE OR REPLACE FUNCTION public.claim_notification_jobs(p_limit integer DEFAULT 10,p_lease_seconds integer DEFAULT 90)
RETURNS TABLE (
  job_id uuid,lease_token uuid,event_type text,payload jsonb,recipient_phone_e164 text,
  artisan_display_name text,trade_name_ar text,city_name_ar text,neighborhood_name_ar text,
  request_reference text,offer_is_actionable boolean
) LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$ SELECT * FROM app_private.claim_notification_jobs(p_limit,p_lease_seconds); $function$;

CREATE OR REPLACE FUNCTION public.complete_notification_job(p_job_id uuid,p_lease_token uuid,p_provider_message_id text DEFAULT NULL)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$ SELECT app_private.complete_notification_job(p_job_id,p_lease_token,p_provider_message_id); $function$;

CREATE OR REPLACE FUNCTION public.fail_notification_job(p_job_id uuid,p_lease_token uuid,p_error_code text,p_retryable boolean DEFAULT true)
RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$ SELECT app_private.fail_notification_job(p_job_id,p_lease_token,p_error_code,p_retryable); $function$;

CREATE OR REPLACE FUNCTION public.cancel_notification_job(p_job_id uuid,p_lease_token uuid,p_reason_code text DEFAULT 'not_actionable')
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$ SELECT app_private.cancel_notification_job(p_job_id,p_lease_token,p_reason_code); $function$;

REVOKE ALL ON FUNCTION app_private.claim_notification_jobs(integer,integer) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION app_private.complete_notification_job(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION app_private.fail_notification_job(uuid,uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION app_private.cancel_notification_job(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.claim_notification_jobs(integer,integer) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.complete_notification_job(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.fail_notification_job(uuid,uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.cancel_notification_job(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_notification_jobs(integer,integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_notification_job(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.fail_notification_job(uuid,uuid,text,boolean) TO service_role;
GRANT EXECUTE ON FUNCTION public.cancel_notification_job(uuid,uuid,text) TO service_role;
