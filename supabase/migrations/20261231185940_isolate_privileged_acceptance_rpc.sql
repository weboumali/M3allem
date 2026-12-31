-- Move SECURITY DEFINER business logic into the non-exposed app_private schema.
CREATE OR REPLACE FUNCTION app_private.accept_lead_offer(p_offer_id uuid,p_idempotency_key uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
 v_user_id uuid:=auth.uid(); v_offer public.lead_offers%ROWTYPE;
 v_request public.requests%ROWTYPE; v_artisan public.artisans%ROWTYPE;
 v_assignment_id uuid; v_has_active_subscription boolean; v_old_status text;
BEGIN
 IF v_user_id IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE='28000'; END IF;
 IF p_offer_id IS NULL OR p_idempotency_key IS NULL THEN RAISE EXCEPTION 'offer_and_idempotency_key_required' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_offer FROM public.lead_offers WHERE id=p_offer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'offer_not_found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_artisan FROM public.artisans WHERE id=v_offer.artisan_id FOR UPDATE;
 IF NOT FOUND OR v_artisan.user_id<>v_user_id THEN RAISE EXCEPTION 'offer_not_owned_by_user' USING ERRCODE='42501'; END IF;
 IF v_offer.status='accepted' THEN
   IF v_offer.acceptance_idempotency_key=p_idempotency_key THEN
     SELECT id INTO v_assignment_id FROM public.assignments WHERE offer_id=v_offer.id;
     IF v_assignment_id IS NULL THEN RAISE EXCEPTION 'accepted_offer_missing_assignment'; END IF;
     RETURN v_assignment_id;
   END IF;
   RAISE EXCEPTION 'offer_already_accepted' USING ERRCODE='23505';
 END IF;
 IF v_offer.status<>'offered' THEN RAISE EXCEPTION 'offer_not_open' USING ERRCODE='55000'; END IF;
 IF v_offer.expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'offer_expired' USING ERRCODE='57014'; END IF;
 IF v_artisan.status<>'approved' THEN RAISE EXCEPTION 'artisan_not_approved' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_request FROM public.requests WHERE id=v_offer.request_id FOR UPDATE;
 IF NOT FOUND OR v_request.status NOT IN ('offered','verified') THEN RAISE EXCEPTION 'request_not_available' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM public.assignments WHERE request_id=v_request.id AND status IN ('assigned','in_progress')) THEN
   RAISE EXCEPTION 'request_already_assigned' USING ERRCODE='23505';
 END IF;
 SELECT EXISTS(SELECT 1 FROM public.subscriptions s WHERE s.artisan_id=v_artisan.id AND s.status='active'
   AND s.starts_at<=clock_timestamp() AND s.ends_at>clock_timestamp()) INTO v_has_active_subscription;
 IF v_artisan.free_leads_remaining>0 THEN
   UPDATE public.artisans SET free_leads_remaining=free_leads_remaining-1,updated_at=clock_timestamp() WHERE id=v_artisan.id;
   INSERT INTO public.financial_ledger(artisan_id,request_id,offer_id,event_type,amount_minor,currency,is_simulated,idempotency_key,metadata)
   VALUES(v_artisan.id,v_request.id,v_offer.id,'free_lead_consumed',0,'MAD',true,p_idempotency_key,
     jsonb_build_object('quota_before',v_artisan.free_leads_remaining,'quota_after',v_artisan.free_leads_remaining-1));
 ELSIF NOT v_has_active_subscription THEN
   INSERT INTO public.financial_ledger(artisan_id,request_id,offer_id,event_type,amount_minor,currency,is_simulated,idempotency_key,metadata)
   VALUES(v_artisan.id,v_request.id,v_offer.id,'paid_lead_simulated',3000,'MAD',true,p_idempotency_key,
     jsonb_build_object('note','simulated only; no collection and no real debt'));
 END IF;
 UPDATE public.lead_offers SET status='accepted',responded_at=clock_timestamp(),accepted_at=clock_timestamp(),
   acceptance_idempotency_key=p_idempotency_key WHERE id=v_offer.id;
 INSERT INTO public.assignments(request_id,offer_id,artisan_id,status) VALUES(v_request.id,v_offer.id,v_artisan.id,'assigned')
   RETURNING id INTO v_assignment_id;
 v_old_status:=v_request.status;
 UPDATE public.requests SET status='assigned',updated_at=clock_timestamp() WHERE id=v_request.id;
 INSERT INTO public.request_status_history(request_id,old_status,new_status,changed_by,reason)
 VALUES(v_request.id,v_old_status,'assigned',v_user_id,'artisan accepted lead offer');
 RETURN v_assignment_id;
END;
$$;
REVOKE ALL ON FUNCTION app_private.accept_lead_offer(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA app_private TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.accept_lead_offer(uuid,uuid) TO authenticated;
DROP FUNCTION IF EXISTS public.accept_lead_offer(uuid,uuid);
CREATE FUNCTION public.accept_lead_offer(p_offer_id uuid,p_idempotency_key uuid)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.accept_lead_offer(p_offer_id,p_idempotency_key); $$;
REVOKE ALL ON FUNCTION public.accept_lead_offer(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.accept_lead_offer(uuid,uuid) TO authenticated;
