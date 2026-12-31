-- Expand the Moroccan location catalog to 15 cities.
-- Additive and re-runnable: existing city and neighborhood rows/IDs are preserved.

INSERT INTO public.cities (slug, name_ar, name_fr)
VALUES
  ('rabat', 'الرباط', 'Rabat'),
  ('marrakech', 'مراكش', 'Marrakech'),
  ('fes', 'فاس', 'Fès'),
  ('tangier', 'طنجة', 'Tanger'),
  ('agadir', 'أكادير', 'Agadir'),
  ('meknes', 'مكناس', 'Meknès'),
  ('oujda', 'وجدة', 'Oujda'),
  ('tetouan', 'تطوان', 'Tétouan'),
  ('kenitra', 'القنيطرة', 'Kénitra'),
  ('safi', 'آسفي', 'Safi'),
  ('beni-mellal', 'بني ملال', 'Béni Mellal'),
  ('el-jadida', 'الجديدة', 'El Jadida'),
  ('nador', 'الناظور', 'Nador'),
  ('mohammedia', 'المحمدية', 'Mohammedia')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.neighborhoods (city_id, name_ar, name_fr)
SELECT c.id, v.name_ar, v.name_fr
FROM (VALUES
  ('rabat', 'أكدال', 'Agdal'),
  ('rabat', 'حسان', 'Hassan'),
  ('rabat', 'يعقوب المنصور', 'Yacoub El Mansour'),
  ('rabat', 'حي الرياض', 'Hay Riad'),
  ('marrakech', 'جليز', 'Guéliz'),
  ('marrakech', 'المدينة العتيقة', 'Médina'),
  ('marrakech', 'سيدي يوسف بن علي', 'Sidi Youssef Ben Ali'),
  ('marrakech', 'المنارة', 'Ménara'),
  ('fes', 'فاس الجديد', 'Fès Jdid'),
  ('fes', 'فاس البالي', 'Fès el Bali'),
  ('fes', 'سايس', 'Saïss'),
  ('fes', 'زواغة', 'Zouagha'),
  ('tangier', 'وسط المدينة', 'Centre-ville'),
  ('tangier', 'بني مكادة', 'Bni Makada'),
  ('tangier', 'مغوغة', 'Mghogha'),
  ('tangier', 'مالاباطا', 'Malabata'),
  ('agadir', 'تالبرجت', 'Talborjt'),
  ('agadir', 'فونتي', 'Founty'),
  ('agadir', 'الداخلة', 'Dakhla'),
  ('agadir', 'بنسركاو', 'Bensergao'),
  ('meknes', 'حمرية', 'Hamria'),
  ('meknes', 'المدينة العتيقة', 'Médina'),
  ('meknes', 'تولال', 'Toulal'),
  ('meknes', 'مرجان', 'Marjane'),
  ('oujda', 'وسط المدينة', 'Centre-ville'),
  ('oujda', 'لازاري', 'Lazaret'),
  ('oujda', 'سيدي يحيى', 'Sidi Yahya'),
  ('oujda', 'القدس', 'Al Qods'),
  ('tetouan', 'المدينة العتيقة', 'Médina'),
  ('tetouan', 'الولاية', 'Wilaya'),
  ('tetouan', 'سانية الرمل', 'Saniat Rmel'),
  ('tetouan', 'كرة السبع', 'Korat Sebaa'),
  ('kenitra', 'المعمورة', 'Maamora'),
  ('kenitra', 'الساكنية', 'Saknia'),
  ('kenitra', 'بير الرامي', 'Bir Rami'),
  ('kenitra', 'فال فلوري', 'Val Fleuri'),
  ('safi', 'المدينة العتيقة', 'Médina'),
  ('safi', 'الهضبة', 'Plateau'),
  ('safi', 'حي السلام', 'Hay Salam'),
  ('safi', 'حي أنس', 'Hay Anas'),
  ('beni-mellal', 'وسط المدينة', 'Centre-ville'),
  ('beni-mellal', 'حي الرياض', 'Hay Riad'),
  ('beni-mellal', 'أولاد حمدان', 'Oulad Hamdane'),
  ('beni-mellal', 'حي الأطلس', 'Hay Atlas'),
  ('el-jadida', 'المدينة العتيقة', 'Médina'),
  ('el-jadida', 'حي السلام', 'Hay Salam'),
  ('el-jadida', 'سيدي بوزيد', 'Sidi Bouzid'),
  ('el-jadida', 'حي المطار', 'Hay Al Matar'),
  ('nador', 'وسط المدينة', 'Centre-ville'),
  ('nador', 'حي المطار', 'Hay Al Matar'),
  ('nador', 'حي المطار القديم', 'Ancien Hay Al Matar'),
  ('nador', 'بوعرك', 'Bouarg'),
  ('mohammedia', 'وسط المدينة', 'Centre-ville'),
  ('mohammedia', 'العالية', 'Al Alia'),
  ('mohammedia', 'رياض السلام', 'Riad Salam'),
  ('mohammedia', 'حي المنتزه', 'Hay Al Mountazah')
) AS v(city_slug, name_ar, name_fr)
JOIN public.cities c ON c.slug = v.city_slug
ON CONFLICT (city_id, name_ar) DO NOTHING;

UPDATE public.cities
SET is_active = true
WHERE slug IN (
  'rabat','marrakech','fes','tangier','agadir','meknes','oujda',
  'tetouan','kenitra','safi','beni-mellal','el-jadida','nador','mohammedia'
);
