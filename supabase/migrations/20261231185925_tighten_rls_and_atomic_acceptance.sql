-- Auth bootstrap, stricter insert policies, policy predicate corrections and FK indexes.
CREATE OR REPLACE FUNCTION app_private.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
 INSERT INTO public.profiles(id,full_name)
 VALUES(NEW.id,left(coalesce(nullif(btrim(NEW.raw_user_meta_data->>'full_name'),''),'New user'),120))
 ON CONFLICT(id) DO NOTHING;
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.handle_new_user() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS on_auth_user_created_profile ON auth.users;
CREATE TRIGGER on_auth_user_created_profile AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION app_private.handle_new_user();

DROP POLICY IF EXISTS artisans_insert_pending_own ON public.artisans;
CREATE POLICY artisans_insert_pending_own ON public.artisans FOR INSERT TO authenticated WITH CHECK (
 user_id=(SELECT auth.uid()) AND status='pending' AND verification_level='unverified' AND free_leads_remaining=5
 AND EXISTS(SELECT 1 FROM public.trades t WHERE t.id=trade_id AND t.is_active)
 AND EXISTS(SELECT 1 FROM public.cities c WHERE c.id=city_id AND c.is_active)
);
DROP POLICY IF EXISTS requests_insert_anon ON public.requests;
CREATE POLICY requests_insert_anon ON public.requests FOR INSERT TO anon WITH CHECK (
 customer_user_id IS NULL AND status='pending'
 AND EXISTS(SELECT 1 FROM public.trades t WHERE t.id=trade_id AND t.is_active)
 AND EXISTS(SELECT 1 FROM public.cities c WHERE c.id=city_id AND c.is_active)
 AND (neighborhood_id IS NULL OR EXISTS(SELECT 1 FROM public.neighborhoods n
   WHERE n.id=neighborhood_id AND n.city_id=city_id AND n.is_active))
);
DROP POLICY IF EXISTS requests_insert_authenticated ON public.requests;
CREATE POLICY requests_insert_authenticated ON public.requests FOR INSERT TO authenticated WITH CHECK (
 customer_user_id=(SELECT auth.uid()) AND status='pending'
 AND EXISTS(SELECT 1 FROM public.trades t WHERE t.id=trade_id AND t.is_active)
 AND EXISTS(SELECT 1 FROM public.cities c WHERE c.id=city_id AND c.is_active)
 AND (neighborhood_id IS NULL OR EXISTS(SELECT 1 FROM public.neighborhoods n
   WHERE n.id=neighborhood_id AND n.city_id=city_id AND n.is_active))
);

DROP POLICY IF EXISTS assignments_select_customer ON public.assignments;
DROP POLICY IF EXISTS assignments_select_artisan ON public.assignments;
CREATE POLICY assignments_select_participant ON public.assignments FOR SELECT TO authenticated USING (
 EXISTS(SELECT 1 FROM public.requests r WHERE r.id=assignments.request_id AND r.customer_user_id=(SELECT auth.uid()))
 OR EXISTS(SELECT 1 FROM public.artisans a WHERE a.id=assignments.artisan_id AND a.user_id=(SELECT auth.uid()))
);
DROP POLICY IF EXISTS request_history_select_customer ON public.request_status_history;
DROP POLICY IF EXISTS request_history_select_artisan ON public.request_status_history;
CREATE POLICY request_history_select_participant ON public.request_status_history FOR SELECT TO authenticated USING (
 EXISTS(SELECT 1 FROM public.requests r WHERE r.id=request_status_history.request_id AND r.customer_user_id=(SELECT auth.uid()))
 OR EXISTS(SELECT 1 FROM public.assignments x JOIN public.artisans a ON a.id=x.artisan_id
   WHERE x.request_id=request_status_history.request_id AND a.user_id=(SELECT auth.uid()))
);
DROP POLICY IF EXISTS reviews_select_customer ON public.reviews;
DROP POLICY IF EXISTS reviews_select_artisan ON public.reviews;
CREATE POLICY reviews_select_participant ON public.reviews FOR SELECT TO authenticated USING (
 reviews.customer_user_id=(SELECT auth.uid())
 OR EXISTS(SELECT 1 FROM public.artisans a WHERE a.id=reviews.artisan_id AND a.user_id=(SELECT auth.uid()))
);
DROP POLICY IF EXISTS reviews_insert_completed_customer ON public.reviews;
CREATE POLICY reviews_insert_completed_customer ON public.reviews FOR INSERT TO authenticated WITH CHECK (
 reviews.customer_user_id=(SELECT auth.uid())
 AND EXISTS(SELECT 1 FROM public.requests r JOIN public.assignments x ON x.request_id=r.id
   WHERE r.id=reviews.request_id AND r.customer_user_id=(SELECT auth.uid())
     AND r.status='completed' AND x.artisan_id=reviews.artisan_id AND x.status='completed')
);

CREATE INDEX admin_actions_admin_user_idx ON public.admin_actions(admin_user_id);
CREATE INDEX artisan_service_areas_city_idx ON public.artisan_service_areas(city_id);
CREATE INDEX artisan_service_areas_neighborhood_idx ON public.artisan_service_areas(neighborhood_id);
CREATE INDEX artisan_status_history_artisan_idx ON public.artisan_status_history(artisan_id);
CREATE INDEX artisan_status_history_changed_by_idx ON public.artisan_status_history(changed_by);
CREATE INDEX artisans_city_idx ON public.artisans(city_id);
CREATE INDEX artisans_trade_idx ON public.artisans(trade_id);
CREATE INDEX financial_ledger_offer_idx ON public.financial_ledger(offer_id);
CREATE INDEX financial_ledger_related_idx ON public.financial_ledger(related_ledger_id);
CREATE INDEX financial_ledger_request_idx ON public.financial_ledger(request_id);
CREATE INDEX notification_jobs_recipient_idx ON public.notification_jobs(recipient_user_id);
CREATE INDEX request_status_history_changed_by_idx ON public.request_status_history(changed_by);
CREATE INDEX requests_city_idx ON public.requests(city_id);
CREATE INDEX requests_customer_idx ON public.requests(customer_user_id);
CREATE INDEX requests_neighborhood_idx ON public.requests(neighborhood_id);
CREATE INDEX requests_trade_idx ON public.requests(trade_id);
CREATE INDEX reviews_artisan_idx ON public.reviews(artisan_id);
CREATE INDEX reviews_customer_idx ON public.reviews(customer_user_id);

CREATE OR REPLACE FUNCTION public.accept_lead_offer(p_offer_id uuid,p_idempotency_key uuid)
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
REVOKE ALL ON FUNCTION public.accept_lead_offer(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.accept_lead_offer(uuid,uuid) TO authenticated;
