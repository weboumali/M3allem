CREATE OR REPLACE FUNCTION app_private.review_artisan(
 p_artisan_id uuid,p_new_status text,p_verification_level text,p_admin_user_id uuid,p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_artisan public.artisans%ROWTYPE;
BEGIN
 IF p_admin_user_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason))<5 THEN
  RAISE EXCEPTION 'admin_identity_and_reason_required' USING ERRCODE='22023';
 END IF;
 IF p_new_status NOT IN ('approved','rejected','suspended') THEN
  RAISE EXCEPTION 'invalid_artisan_review_status' USING ERRCODE='22023';
 END IF;
 IF p_verification_level NOT IN ('unverified','basic','verified') THEN
  RAISE EXCEPTION 'invalid_verification_level' USING ERRCODE='22023';
 END IF;
 IF p_new_status='approved' AND p_verification_level='unverified' THEN
  RAISE EXCEPTION 'approved_artisan_requires_verification_level' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_artisan FROM public.artisans WHERE id=p_artisan_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'artisan_not_found' USING ERRCODE='P0002'; END IF;
 UPDATE public.artisans SET status=p_new_status,verification_level=p_verification_level,updated_at=clock_timestamp()
 WHERE id=p_artisan_id;
 INSERT INTO public.artisan_status_history(artisan_id,old_status,new_status,changed_by,reason)
 VALUES(p_artisan_id,v_artisan.status,p_new_status,p_admin_user_id,p_reason);
 INSERT INTO public.admin_actions(admin_user_id,action_type,target_type,target_id,reason,metadata)
 VALUES(p_admin_user_id,'review_artisan','artisan',p_artisan_id::text,p_reason,
  jsonb_build_object('old_status',v_artisan.status,'new_status',p_new_status,'verification_level',p_verification_level));
END;
$$;
REVOKE ALL ON FUNCTION app_private.review_artisan(uuid,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION app_private.review_artisan(uuid,text,text,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION public.review_artisan(
 p_artisan_id uuid,p_new_status text,p_verification_level text,p_admin_user_id uuid,p_reason text
)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $$ SELECT app_private.review_artisan(p_artisan_id,p_new_status,p_verification_level,p_admin_user_id,p_reason); $$;
REVOKE ALL ON FUNCTION public.review_artisan(uuid,text,text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.review_artisan(uuid,text,text,uuid,text) TO service_role;
