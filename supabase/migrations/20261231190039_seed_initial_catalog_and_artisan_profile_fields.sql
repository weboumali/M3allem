-- Seed only the service/city/neighborhood choices already present in index.html.
INSERT INTO public.trades(slug,name_ar,name_fr) VALUES
 ('plumbing','السباكة','Plomberie'),
 ('electrical','الكهرباء','Électricité'),
 ('hvac','التبريد والتكييف','Climatisation'),
 ('carpentry','النجارة','Menuiserie'),
 ('painting','الصباغة والديكور','Peinture et décoration'),
 ('general-maintenance','صيانة عامة','Maintenance générale')
ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.cities(slug,name_ar,name_fr)
VALUES ('casablanca','الدار البيضاء','Casablanca')
ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.neighborhoods(city_id,name_ar,name_fr)
SELECT c.id,v.name_ar,v.name_fr
FROM public.cities c
CROSS JOIN (VALUES ('المعاريف','Maârif'),('الأنفا','Anfa')) AS v(name_ar,name_fr)
WHERE c.slug='casablanca'
ON CONFLICT (city_id,name_ar) DO NOTHING;
ALTER TABLE public.artisans ADD COLUMN experience_years smallint NOT NULL DEFAULT 0
CHECK (experience_years BETWEEN 0 AND 50);
GRANT INSERT ON public.artisan_service_areas TO authenticated;
CREATE POLICY artisan_areas_insert_own ON public.artisan_service_areas
FOR INSERT TO authenticated WITH CHECK (
 EXISTS (SELECT 1 FROM public.artisans a WHERE a.id=artisan_id
   AND a.user_id=(SELECT auth.uid()) AND a.status='pending')
 AND EXISTS (SELECT 1 FROM public.cities c WHERE c.id=city_id AND c.is_active)
 AND (neighborhood_id IS NULL OR EXISTS (SELECT 1 FROM public.neighborhoods n
   WHERE n.id=neighborhood_id AND n.city_id=city_id AND n.is_active))
);
