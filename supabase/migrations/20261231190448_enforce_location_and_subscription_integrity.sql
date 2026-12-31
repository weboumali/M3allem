ALTER TABLE public.neighborhoods
  ADD CONSTRAINT neighborhoods_city_id_id_unique UNIQUE (city_id,id);
ALTER TABLE public.requests
  ADD CONSTRAINT requests_city_neighborhood_fk
  FOREIGN KEY (city_id,neighborhood_id)
  REFERENCES public.neighborhoods(city_id,id) ON DELETE RESTRICT;
ALTER TABLE public.artisan_service_areas
  ADD CONSTRAINT artisan_areas_city_neighborhood_fk
  FOREIGN KEY (city_id,neighborhood_id)
  REFERENCES public.neighborhoods(city_id,id) ON DELETE RESTRICT;
ALTER TABLE public.subscriptions
  ADD CONSTRAINT subscriptions_active_requires_payment_reference
  CHECK (status <> 'active' OR provider_reference IS NOT NULL);
CREATE UNIQUE INDEX subscriptions_one_active_per_artisan
  ON public.subscriptions(artisan_id) WHERE status='active';
