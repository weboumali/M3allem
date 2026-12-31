-- Request distribution, rejection/expiry, assignment progress and admin-reviewed disputes.
CREATE TABLE public.disputes (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 request_id uuid NOT NULL REFERENCES public.requests(id) ON DELETE RESTRICT,
 artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
 submitted_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 original_ledger_id uuid REFERENCES public.financial_ledger(id) ON DELETE RESTRICT,
 reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 10 AND 2000),
 status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted','under_review','approved','rejected')),
 admin_decision text,
 resolved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 resolved_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((status NOT IN ('approved','rejected')) OR (resolved_at IS NOT NULL AND resolved_by IS NOT NULL))
);
CREATE INDEX disputes_request_idx ON public.disputes(request_id,created_at DESC);
CREATE INDEX disputes_artisan_idx ON public.disputes(artisan_id,status);
ALTER TABLE public.disputes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.disputes TO authenticated;
CREATE POLICY disputes_select_participant ON public.disputes FOR SELECT TO authenticated USING (
 submitted_by=(SELECT auth.uid())
 OR EXISTS(SELECT 1 FROM public.artisans a WHERE a.id=disputes.artisan_id AND a.user_id=(SELECT auth.uid()))
 OR EXISTS(SELECT 1 FROM public.requests r WHERE r.id=disputes.request_id AND r.customer_user_id=(SELECT auth.uid()))
);
CREATE POLICY disputes_insert_participant ON public.disputes FOR INSERT TO authenticated WITH CHECK (
 submitted_by=(SELECT auth.uid()) AND status='submitted'
 AND EXISTS(SELECT 1 FROM public.assignments x JOIN public.requests r ON r.id=x.request_id
  WHERE x.request_id=disputes.request_id AND x.artisan_id=disputes.artisan_id
   AND (EXISTS(SELECT 1 FROM public.artisans a WHERE a.id=x.artisan_id AND a.user_id=(SELECT auth.uid()))
    OR r.customer_user_id=(SELECT auth.uid())))
);

CREATE OR REPLACE FUNCTION app_private.create_next_offer(p_request_id uuid,p_changed_by uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_request public.requests%ROWTYPE; v_artisan public.artisans%ROWTYPE; v_offer_id uuid; v_old_status text;
BEGIN
 SELECT * INTO v_request FROM public.requests WHERE id=p_request_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found' USING ERRCODE='P0002'; END IF;
 SELECT id INTO v_offer_id FROM public.lead_offers WHERE request_id=p_request_id AND status='offered' AND expires_at>clock_timestamp()
 ORDER BY offered_at DESC LIMIT 1;
 IF v_offer_id IS NOT NULL THEN RETURN v_offer_id; END IF;
 IF v_request.status NOT IN ('verified','offered','unassigned') THEN RAISE EXCEPTION 'request_not_dispatchable' USING ERRCODE='55000'; END IF;
 SELECT a.* INTO v_artisan FROM public.artisans a
 WHERE a.status='approved' AND a.trade_id=v_request.trade_id
 AND (a.city_id=v_request.city_id OR EXISTS(SELECT 1 FROM public.artisan_service_areas asa
  WHERE asa.artisan_id=a.id AND asa.city_id=v_request.city_id
  AND (asa.neighborhood_id IS NULL OR asa.neighborhood_id=v_request.neighborhood_id)))
 AND NOT EXISTS(SELECT 1 FROM public.lead_offers lo WHERE lo.request_id=p_request_id AND lo.artisan_id=a.id)
 ORDER BY a.created_at ASC,a.id ASC LIMIT 1 FOR UPDATE OF a SKIP LOCKED;
 v_old_status:=v_request.status;
 IF NOT FOUND THEN
  UPDATE public.requests SET status='unassigned',updated_at=clock_timestamp() WHERE id=p_request_id;
  INSERT INTO public.request_status_history(request_id,old_status,new_status,changed_by,reason)
  VALUES(p_request_id,v_old_status,'unassigned',p_changed_by,'no eligible artisan available');
  RETURN NULL;
 END IF;
 INSERT INTO public.lead_offers(request_id,artisan_id,offered_at,expires_at)
 VALUES(p_request_id,v_artisan.id,clock_timestamp(),clock_timestamp()+interval '25 minutes') RETURNING id INTO v_offer_id;
 UPDATE public.requests SET status='offered',updated_at=clock_timestamp() WHERE id=p_request_id;
 INSERT INTO public.request_status_history(request_id,old_status,new_status,changed_by,reason)
 VALUES(p_request_id,v_old_status,'offered',p_changed_by,'lead offer sent to next eligible artisan');
 INSERT INTO public.notification_jobs(recipient_user_id,event_type,payload,idempotency_key)
 VALUES(v_artisan.user_id,'lead_offer_created',
  jsonb_build_object('offer_id',v_offer_id,'request_id',p_request_id,'expires_at',clock_timestamp()+interval '25 minutes'),
  'lead-offer:'||v_offer_id::text) ON CONFLICT(idempotency_key) DO NOTHING;
 RETURN v_offer_id;
END;
$$;
REVOKE ALL ON FUNCTION app_private.create_next_offer(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION app_private.dispatch_verified_request(p_request_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_request public.requests%ROWTYPE; v_old_status text;
BEGIN
 SELECT * INTO v_request FROM public.requests WHERE id=p_request_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found' USING ERRCODE='P0002'; END IF;
 IF v_request.status='pending' THEN
  v_old_status:=v_request.status;
  UPDATE public.requests SET status='verified',updated_at=clock_timestamp() WHERE id=p_request_id;
  INSERT INTO public.request_status_history(request_id,old_status,new_status,reason)
  VALUES(p_request_id,v_old_status,'verified','verified by trusted backend');
 ELSIF v_request.status NOT IN ('verified','offered','unassigned') THEN
  RAISE EXCEPTION 'request_not_dispatchable' USING ERRCODE='55000';
 END IF;
 RETURN app_private.create_next_offer(p_request_id,NULL);
END;
$$;
REVOKE ALL ON FUNCTION app_private.dispatch_verified_request(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA app_private TO service_role;
GRANT EXECUTE ON FUNCTION app_private.dispatch_verified_request(uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.dispatch_verified_request(p_request_id uuid)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.dispatch_verified_request(p_request_id); $$;
REVOKE ALL ON FUNCTION public.dispatch_verified_request(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dispatch_verified_request(uuid) TO service_role;

CREATE OR REPLACE FUNCTION app_private.reject_lead_offer(p_offer_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_user_id uuid:=auth.uid(); v_offer public.lead_offers%ROWTYPE; v_artisan public.artisans%ROWTYPE;
BEGIN
 IF v_user_id IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE='28000'; END IF;
 SELECT * INTO v_offer FROM public.lead_offers WHERE id=p_offer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'offer_not_found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_artisan FROM public.artisans WHERE id=v_offer.artisan_id;
 IF v_artisan.user_id<>v_user_id THEN RAISE EXCEPTION 'offer_not_owned_by_user' USING ERRCODE='42501'; END IF;
 IF v_offer.status<>'offered' THEN RAISE EXCEPTION 'offer_not_open' USING ERRCODE='55000'; END IF;
 IF v_offer.expires_at<=clock_timestamp() THEN
  UPDATE public.lead_offers SET status='expired',responded_at=clock_timestamp() WHERE id=p_offer_id;
 ELSE
  UPDATE public.lead_offers SET status='rejected',responded_at=clock_timestamp() WHERE id=p_offer_id;
 END IF;
 RETURN app_private.create_next_offer(v_offer.request_id,v_user_id);
END;
$$;
REVOKE ALL ON FUNCTION app_private.reject_lead_offer(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.reject_lead_offer(uuid) TO authenticated;
CREATE OR REPLACE FUNCTION public.reject_lead_offer(p_offer_id uuid)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.reject_lead_offer(p_offer_id); $$;
REVOKE ALL ON FUNCTION public.reject_lead_offer(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reject_lead_offer(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.expire_due_lead_offers()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_offer_id uuid; v_request_id uuid; v_count integer:=0;
BEGIN
 FOR v_offer_id IN
  SELECT id FROM public.lead_offers WHERE status='offered' AND expires_at<=clock_timestamp()
  ORDER BY expires_at LIMIT 100 FOR UPDATE SKIP LOCKED
 LOOP
  SELECT request_id INTO v_request_id FROM public.lead_offers WHERE id=v_offer_id;
  UPDATE public.lead_offers SET status='expired',responded_at=clock_timestamp()
   WHERE id=v_offer_id AND status='offered';
  IF FOUND THEN PERFORM app_private.create_next_offer(v_request_id,NULL); v_count:=v_count+1; END IF;
 END LOOP;
 RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION app_private.expire_due_lead_offers() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.expire_due_lead_offers() TO service_role;
CREATE OR REPLACE FUNCTION public.expire_due_lead_offers()
RETURNS integer LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.expire_due_lead_offers(); $$;
REVOKE ALL ON FUNCTION public.expire_due_lead_offers() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.expire_due_lead_offers() TO service_role;

CREATE OR REPLACE FUNCTION app_private.update_assignment_status(p_assignment_id uuid,p_new_status text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_user_id uuid:=auth.uid(); v_assignment public.assignments%ROWTYPE; v_artisan_user_id uuid; v_request_status text;
BEGIN
 IF v_user_id IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE='28000'; END IF;
 IF p_new_status NOT IN ('in_progress','completed') THEN RAISE EXCEPTION 'invalid_assignment_transition' USING ERRCODE='22023'; END IF;
 SELECT x.* INTO v_assignment FROM public.assignments x WHERE x.id=p_assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'assignment_not_found' USING ERRCODE='P0002'; END IF;
 SELECT a.user_id INTO v_artisan_user_id FROM public.artisans a WHERE a.id=v_assignment.artisan_id;
 IF v_artisan_user_id<>v_user_id THEN RAISE EXCEPTION 'assignment_not_owned_by_user' USING ERRCODE='42501'; END IF;
 IF (v_assignment.status='assigned' AND p_new_status<>'in_progress')
  OR (v_assignment.status='in_progress' AND p_new_status<>'completed') THEN
  RAISE EXCEPTION 'invalid_assignment_transition' USING ERRCODE='55000';
 END IF;
 UPDATE public.assignments SET status=p_new_status,
  completed_at=CASE WHEN p_new_status='completed' THEN clock_timestamp() ELSE completed_at END
 WHERE id=p_assignment_id;
 SELECT status INTO v_request_status FROM public.requests WHERE id=v_assignment.request_id FOR UPDATE;
 UPDATE public.requests SET status=p_new_status,updated_at=clock_timestamp() WHERE id=v_assignment.request_id;
 INSERT INTO public.request_status_history(request_id,old_status,new_status,changed_by,reason)
 VALUES(v_assignment.request_id,v_request_status,p_new_status,v_user_id,'artisan updated assignment status');
END;
$$;
REVOKE ALL ON FUNCTION app_private.update_assignment_status(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.update_assignment_status(uuid,text) TO authenticated;
CREATE OR REPLACE FUNCTION public.update_assignment_status(p_assignment_id uuid,p_new_status text)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.update_assignment_status(p_assignment_id,p_new_status); $$;
REVOKE ALL ON FUNCTION public.update_assignment_status(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.update_assignment_status(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.resolve_dispute(p_dispute_id uuid,p_decision text,p_admin_user_id uuid,p_admin_notes text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_dispute public.disputes%ROWTYPE; v_original public.financial_ledger%ROWTYPE;
BEGIN
 IF p_decision NOT IN ('approved','rejected') OR p_admin_notes IS NULL OR length(btrim(p_admin_notes))<5 THEN
  RAISE EXCEPTION 'valid_decision_and_notes_required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_dispute FROM public.disputes WHERE id=p_dispute_id FOR UPDATE;
 IF NOT FOUND OR v_dispute.status NOT IN ('submitted','under_review') THEN
  RAISE EXCEPTION 'dispute_not_resolvable' USING ERRCODE='55000';
 END IF;
 IF p_decision='approved' AND v_dispute.original_ledger_id IS NOT NULL THEN
  SELECT * INTO v_original FROM public.financial_ledger WHERE id=v_dispute.original_ledger_id FOR UPDATE;
  IF NOT FOUND OR v_original.artisan_id<>v_dispute.artisan_id OR v_original.event_type<>'paid_lead_simulated' THEN
   RAISE EXCEPTION 'credit_requires_matching_simulated_paid_lead' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.financial_ledger(artisan_id,request_id,offer_id,event_type,amount_minor,currency,
   is_simulated,idempotency_key,related_ledger_id,metadata)
  VALUES(v_original.artisan_id,v_original.request_id,v_original.offer_id,'credit_simulated',v_original.amount_minor,
   'MAD',true,gen_random_uuid(),v_original.id,
   jsonb_build_object('dispute_id',v_dispute.id,'decision',p_decision,'note','simulated credit only'));
 END IF;
 UPDATE public.disputes SET status=p_decision,admin_decision=p_admin_notes,
  resolved_by=p_admin_user_id,resolved_at=clock_timestamp() WHERE id=p_dispute_id;
 INSERT INTO public.admin_actions(admin_user_id,action_type,target_type,target_id,reason,metadata)
 VALUES(p_admin_user_id,'resolve_dispute','dispute',p_dispute_id::text,p_admin_notes,
  jsonb_build_object('decision',p_decision));
END;
$$;
REVOKE ALL ON FUNCTION app_private.resolve_dispute(uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.resolve_dispute(uuid,text,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION public.resolve_dispute(p_dispute_id uuid,p_decision text,p_admin_user_id uuid,p_admin_notes text)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.resolve_dispute(p_dispute_id,p_decision,p_admin_user_id,p_admin_notes); $$;
REVOKE ALL ON FUNCTION public.resolve_dispute(uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.resolve_dispute(uuid,text,uuid,text) TO service_role;
