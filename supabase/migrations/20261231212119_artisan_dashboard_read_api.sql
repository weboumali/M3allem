-- Secure, artisan-scoped read model for the artisan operations dashboard.
-- The public wrapper is SECURITY INVOKER; only the isolated app_private
-- implementation runs with elevated privileges and verifies auth.uid().

create or replace function app_private.get_my_artisan_dashboard()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_artisan public.artisans%rowtype;
  v_result jsonb;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select a.*
    into v_artisan
  from public.artisans a
  where a.user_id = v_user_id
  limit 1;

  if not found then
    raise exception 'artisan_profile_not_found' using errcode = 'P0002';
  end if;

  select jsonb_build_object(
    'generated_at', clock_timestamp(),
    'artisan', jsonb_build_object(
      'id', v_artisan.id,
      'display_name', v_artisan.display_name,
      'status', v_artisan.status,
      'verification_level', v_artisan.verification_level,
      'experience_years', v_artisan.experience_years,
      'free_leads_remaining', v_artisan.free_leads_remaining,
      'trade', (
        select jsonb_build_object('id', t.id, 'name_ar', t.name_ar, 'slug', t.slug)
        from public.trades t
        where t.id = v_artisan.trade_id
      ),
      'city', (
        select jsonb_build_object('id', c.id, 'name_ar', c.name_ar, 'slug', c.slug)
        from public.cities c
        where c.id = v_artisan.city_id
      )
    ),
    'stats', jsonb_build_object(
      'pending_offers', (
        select count(*)::integer
        from public.lead_offers lo
        where lo.artisan_id = v_artisan.id
          and lo.status = 'offered'
          and lo.expires_at > clock_timestamp()
      ),
      'active_assignments', (
        select count(*)::integer
        from public.assignments a
        where a.artisan_id = v_artisan.id
          and a.status in ('assigned', 'in_progress')
      ),
      'completed_assignments', (
        select count(*)::integer
        from public.assignments a
        where a.artisan_id = v_artisan.id
          and a.status = 'completed'
      ),
      'active_subscription', exists (
        select 1
        from public.subscriptions s
        where s.artisan_id = v_artisan.id
          and s.status = 'active'
          and s.starts_at <= clock_timestamp()
          and s.ends_at > clock_timestamp()
      )
    ),
    'coverage', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'city_id', asa.city_id,
          'city_name', c.name_ar,
          'neighborhood_id', asa.neighborhood_id,
          'neighborhood_name', n.name_ar,
          'is_city_wide', asa.neighborhood_id is null
        )
        order by n.name_ar nulls first
      )
      from public.artisan_service_areas asa
      join public.cities c on c.id = asa.city_id
      left join public.neighborhoods n on n.id = asa.neighborhood_id
      where asa.artisan_id = v_artisan.id
    ), '[]'::jsonb),
    'offers', coalesce((
      select jsonb_agg(to_jsonb(o) order by o.offered_at desc)
      from (
        select
          lo.id,
          lo.request_id,
          lo.status as stored_status,
          case
            when lo.status = 'offered' and lo.expires_at <= clock_timestamp() then 'expired'
            else lo.status
          end as display_status,
          lo.offered_at,
          lo.expires_at,
          lo.responded_at,
          lo.accepted_at,
          r.description as request_description,
          r.status as request_status,
          r.created_at as request_created_at,
          t.name_ar as trade_name,
          c.name_ar as city_name,
          n.name_ar as neighborhood_name
        from public.lead_offers lo
        join public.requests r on r.id = lo.request_id
        left join public.trades t on t.id = r.trade_id
        left join public.cities c on c.id = r.city_id
        left join public.neighborhoods n on n.id = r.neighborhood_id
        where lo.artisan_id = v_artisan.id
        order by lo.offered_at desc
        limit 50
      ) o
    ), '[]'::jsonb),
    'assignments', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.assigned_at desc)
      from (
        select
          a.id,
          a.request_id,
          a.status,
          a.assigned_at,
          a.completed_at,
          r.description as request_description,
          r.status as request_status,
          r.created_at as request_created_at,
          r.customer_name,
          r.customer_phone_e164,
          t.name_ar as trade_name,
          c.name_ar as city_name,
          n.name_ar as neighborhood_name
        from public.assignments a
        join public.requests r on r.id = a.request_id
        left join public.trades t on t.id = r.trade_id
        left join public.cities c on c.id = r.city_id
        left join public.neighborhoods n on n.id = r.neighborhood_id
        where a.artisan_id = v_artisan.id
        order by a.assigned_at desc
        limit 50
      ) x
    ), '[]'::jsonb)
  )
  into v_result;

  return v_result;
end;
$function$;

revoke all on function app_private.get_my_artisan_dashboard() from public;
revoke all on function app_private.get_my_artisan_dashboard() from anon;
grant usage on schema app_private to authenticated;
grant execute on function app_private.get_my_artisan_dashboard() to authenticated;

create or replace function public.get_my_artisan_dashboard()
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select app_private.get_my_artisan_dashboard();
$function$;

revoke all on function public.get_my_artisan_dashboard() from public;
revoke all on function public.get_my_artisan_dashboard() from anon;
grant execute on function public.get_my_artisan_dashboard() to authenticated;
