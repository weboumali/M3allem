-- Cover the composite city/neighborhood foreign keys with matching leading-column indexes.
-- This is additive and safe for the current empty application tables.
CREATE INDEX IF NOT EXISTS artisan_service_areas_city_neighborhood_idx
  ON public.artisan_service_areas (city_id, neighborhood_id);

CREATE INDEX IF NOT EXISTS requests_city_neighborhood_idx
  ON public.requests (city_id, neighborhood_id);
